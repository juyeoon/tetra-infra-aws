# CloudFront 접근 로그 — standard logging v2 (CloudWatch 로그 전송, 원본은 us-east-1)
# → 20-platform 로그 버킷의 cloudfront/ (버킷 정책은 20-platform 이 관리 — 같은 MR 에서 허용 추가)
# 필드는 AWS 기본값에서 둘을 뺀다: cs-uri-query(세션 URL 의 JWT) · cs(Cookie)(세션 쿠키 TETRA_SID)
#   허용 필드 목록: aws logs describe-configuration-templates --region us-east-1 --service cloudfront
locals {
  log_fields = [
    "date", "time", "timestamp(ms)", "x-edge-location", "x-edge-request-id",
    "c-ip", "c-port", "c-country", "asn", "x-forwarded-for",
    "cs-method", "cs-protocol", "cs-protocol-version", "cs(Host)", "x-host-header", "cs-uri-stem",
    "cs(Referer)", "cs(User-Agent)", "cs-bytes",
    "sc-status", "sc-bytes", "sc-content-type", "sc-content-len",
    "time-taken", "time-to-first-byte", "origin-fbl", "origin-lbl",
    "x-edge-result-type", "x-edge-response-result-type", "x-edge-detailed-result-type",
    "cache-behavior-path-pattern", "ssl-protocol", "ssl-cipher", "distribution-tenant-id",
  ]
}

resource "aws_cloudwatch_log_delivery_source" "cloudfront" {
  region       = "us-east-1"
  name         = "${local.name}-cloudfront-mt"
  log_type     = "ACCESS_LOGS"
  resource_arn = aws_cloudfront_multitenant_distribution.this.arn
}

resource "aws_cloudwatch_log_delivery_destination" "s3" {
  region        = "us-east-1"
  name          = "${local.name}-cloudfront-s3"
  output_format = "json"
  delivery_destination_configuration {
    destination_resource_arn = "arn:aws:s3:::${local.logs_bucket}/${var.log_prefix}"
  }
}

resource "aws_cloudwatch_log_delivery" "cloudfront" {
  region                   = "us-east-1"
  delivery_source_name     = aws_cloudwatch_log_delivery_source.cloudfront.name
  delivery_destination_arn = aws_cloudwatch_log_delivery_destination.s3.arn
  record_fields            = local.log_fields
}
