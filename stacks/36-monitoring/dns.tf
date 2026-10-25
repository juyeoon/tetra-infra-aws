# 내부 서비스 이름 (2026-10-26): VPC 안에서만 풀리는 사설 영역 tetra.internal
# - Console · Portal: http://prometheus.tetra.internal:9090 (35-web prometheus_url)
# gitlab.tetra 영역(15-gitlab)과는 별개 — 그 영역은 건드리지 않는다

resource "aws_route53_zone" "internal" {
  name    = var.internal_zone_name
  comment = "Internal service names inside VPC"

  vpc {
    vpc_id = local.vpc_id
  }
}

resource "aws_route53_record" "prometheus" {
  zone_id = aws_route53_zone.internal.zone_id
  name    = "${var.prometheus_record_name}.${var.internal_zone_name}"
  type    = "A"

  alias {
    name                   = aws_lb.prometheus.dns_name
    zone_id                = aws_lb.prometheus.zone_id
    evaluate_target_health = false
  }
}
