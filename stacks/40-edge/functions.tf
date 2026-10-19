# KVS + Function 2 (JYP 실습 코드 기반 — 런북 9-0 #1 · #2)
# KVS 키는 Terraform 이 다루지 않는다: 키 {slug}.{tenant_id}, 값 {"eventId":<숫자>,"active":<bool>,"entryOpen":<bool>}
#   → 승인 · 준비 · 종료 워크플로우가 cloudfront-keyvaluestore API 로 넣고 지운다
resource "aws_cloudfront_key_value_store" "router" {
  name    = "${local.name}-router-kvs"
  comment = "{slug}.{tenant_id} -> {eventId, active, entryOpen}. 키는 워크플로우가 API 로 관리"
}

# publish = true 라 apply 즉시 LIVE (모든 테넌트 공유) → 코드를 바꾸면 apply 전에 tests/ 두 스크립트를 DEVELOPMENT 로 통과시킨다
resource "aws_cloudfront_function" "router" {
  name    = "${local.name}-router"
  runtime = "cloudfront-js-2.0"
  comment = "slug 호스트 -> /{eventId}/... 재작성, 비활성 · 없는 이벤트 404"
  publish = true
  code = templatefile("${path.module}/functions/router.js", {
    kvs_id = aws_cloudfront_key_value_store.router.id
  })
  key_value_store_associations = [aws_cloudfront_key_value_store.router.arn]
}

resource "aws_cloudfront_function" "api_gate" {
  name    = "${local.name}-api-gate"
  runtime = "cloudfront-js-2.0"
  comment = "입장 전 /api/* 503(세션 302), 종료 · 없는 이벤트 404, 통과 시 x-tetra-event-id"
  publish = true
  code = templatefile("${path.module}/functions/api-gate.js", {
    kvs_id = aws_cloudfront_key_value_store.router.id
  })
  key_value_store_associations = [aws_cloudfront_key_value_store.router.arn]
}
