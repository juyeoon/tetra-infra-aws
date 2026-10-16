# SES 발신 도메인 인증 — 샌드박스 유지 (런북 0-5). 발신 예: noreply@tetraops.cloud
# 쓰는 곳: 운영 자동화(개인키·계정 안내 메일, JYP) · GitLab SMTP(나중)

resource "aws_sesv2_email_identity" "issuance" {
  email_identity = var.issuance_domain # 도메인 인증 + Easy DKIM(RSA 2048)
}

# DKIM CNAME 3개 — 메일이 이 도메인에서 왔다는 서명 검증용
resource "aws_route53_record" "ses_dkim" {
  count = 3

  zone_id = data.aws_route53_zone.issuance.zone_id
  name    = "${aws_sesv2_email_identity.issuance.dkim_signing_attributes[0].tokens[count.index]}._domainkey.${var.issuance_domain}"
  type    = "CNAME"
  ttl     = 600
  records = ["${aws_sesv2_email_identity.issuance.dkim_signing_attributes[0].tokens[count.index]}.dkim.amazonses.com"]
}

# DMARC — 지금은 관찰만(p=none). 스팸함 판정 개선에 도움
resource "aws_route53_record" "dmarc" {
  zone_id = data.aws_route53_zone.issuance.zone_id
  name    = "_dmarc.${var.issuance_domain}"
  type    = "TXT"
  ttl     = 600
  records = ["v=DMARC1; p=none;"]
}
