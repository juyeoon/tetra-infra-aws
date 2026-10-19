# 캐시 정책 2 (헤더 · 쿠키 · 쿼리를 캐시 키에 넣지 않는다 — 쿼리로 캐시를 깨지 못하게)
resource "aws_cloudfront_cache_policy" "cursor" {
  name        = "${local.name}-cursor-1s"
  comment     = "서빙 커서 — 엣지 1초 (앱이 s-maxage=1)"
  min_ttl     = 0
  default_ttl = 1
  max_ttl     = 1
  parameters_in_cache_key_and_forwarded_to_origin {
    enable_accept_encoding_gzip   = true
    enable_accept_encoding_brotli = true
    cookies_config {
      cookie_behavior = "none"
    }
    headers_config {
      header_behavior = "none"
    }
    query_strings_config {
      query_string_behavior = "none"
    }
  }
}

resource "aws_cloudfront_cache_policy" "static" {
  name        = "${local.name}-static"
  comment     = "이벤트 화면 · event.json — 헤더 없는 파일 60초, app-assets 는 업로드 때 1년 immutable"
  min_ttl     = 0
  default_ttl = 60
  max_ttl     = 31536000
  parameters_in_cache_key_and_forwarded_to_origin {
    enable_accept_encoding_gzip   = true
    enable_accept_encoding_brotli = true
    cookies_config {
      cookie_behavior = "none"
    }
    headers_config {
      header_behavior = "none"
    }
    query_strings_config {
      query_string_behavior = "none"
    }
  }
}
