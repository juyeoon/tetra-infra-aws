# 인증서 (ACM 서울, DNS 검증 — 자동 갱신) · 공개 서비스의 별칭 레코드
# Console 은 internal ALB 라 공개 A 레코드를 만들지 않는다 — 운영자는 hosts 127.0.0.1 console.<도메인> + 포트 포워딩 (4-6-2절)

resource "aws_acm_certificate" "this" {
  for_each          = var.services
  domain_name       = each.value.domain
  validation_method = "DNS"
  tags              = { Name = "${local.name}-${each.key}" }

  lifecycle {
    create_before_destroy = true
  }
}

locals {
  cert_validation = merge([
    for k, c in aws_acm_certificate.this : {
      for o in c.domain_validation_options : "${k}:${o.domain_name}" => {
        zone   = var.services[k].zone
        name   = o.resource_record_name
        type   = o.resource_record_type
        record = o.resource_record_value
      }
    }
  ]...)
}

resource "aws_route53_record" "cert_validation" {
  for_each        = local.cert_validation
  zone_id         = data.aws_route53_zone.this[each.value.zone].zone_id
  name            = each.value.name
  type            = each.value.type
  records         = [each.value.record]
  ttl             = 300
  allow_overwrite = true
}

resource "aws_acm_certificate_validation" "this" {
  for_each        = aws_acm_certificate.this
  certificate_arn = each.value.arn
  validation_record_fqdns = [
    for k, r in aws_route53_record.cert_validation : r.fqdn if startswith(k, "${each.key}:")
  ]
}

resource "aws_route53_record" "alias" {
  for_each = { for k, s in var.services : k => s if s.public }
  zone_id  = data.aws_route53_zone.this[each.value.zone].zone_id
  name     = each.value.domain
  type     = "A"

  alias {
    name                   = aws_lb.this[each.key].dns_name
    zone_id                = aws_lb.this[each.key].zone_id
    evaluate_target_health = true
  }
}
