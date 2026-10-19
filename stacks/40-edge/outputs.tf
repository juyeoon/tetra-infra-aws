# JYP(ops-workflows)와 약속한 이름 — 바꾸면 CD-handsoff.md · 인수인계 문서도 같이 (런북 9-1)
output "template_bucket" {
  description = "앱 빌드 원본 — CD 가 apps/<type>/ 에 올리고 WF1-2 가 테넌트 버킷으로 복사"
  value       = aws_s3_bucket.templates.bucket
}

output "distribution_id" {
  description = "WF5 가 distribution tenant 를 이 배포에 만든다"
  value       = aws_cloudfront_multitenant_distribution.this.id
}

output "distribution_arn" {
  description = "테넌트 콘텐츠 버킷 정책(OAC)의 AWS:SourceArn"
  value       = aws_cloudfront_multitenant_distribution.this.arn
}

output "connection_group_id" {
  value = data.aws_cloudfront_connection_group.default.id
}

output "connection_group_routing_endpoint" {
  description = "WF5 의 Route53 *.<tenant>.tetraops.cloud 레코드가 가리킬 이름"
  value       = data.aws_cloudfront_connection_group.default.routing_endpoint
}

output "kvs_arn" {
  description = "WF1-2 · WF2 · WF4 가 키 {slug}.{tenant_id} 를 넣고 바꾸고 지운다"
  value       = aws_cloudfront_key_value_store.router.arn
}

output "waf_web_acl_arn" {
  value = aws_wafv2_web_acl.edge.arn
}
