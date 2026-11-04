# 멀티테넌트 배포 — 테넌트(WF5)가 distribution tenant 로 붙고, 파라미터 bucketName 으로 자기 콘텐츠 버킷을 고른다
# behavior 는 위에서부터 처음 맞는 하나만 → ① cursor ② /api/* ③ 기본(S3) 순서를 바꾸지 않는다 (런북 9-1)
locals {
  origin_s3  = "tenant-s3"
  origin_api = "issuance-alb"
}

resource "aws_cloudfront_multitenant_distribution" "this" {
  comment      = "${local.name}-mt - issuance events {slug}.{tenant_id}.tetraops.cloud" # API 값은 영문으로(WAF 처럼 거부될 수 있음)
  enabled      = true
  http_version = "http2and3"
  web_acl_id   = var.waf_attach ? aws_wafv2_web_acl.edge.arn : null
  # ⚠ 이 배포의 수정(UpdateDistribution)은 provider aws 6.69.1 에서 실패한다 — custom_error_response 의 빈 response_code ·
  #   response_page_path 를 요청에서 빼는데 멀티테넌트 배포는 그 칸이 있어야 받는다(IllegalUpdate, CloudTrail 11-04 확인).
  #   만들기(10-19)는 됐고, 수정이 성공한 건 CLI 로 전체 설정을 보낸 10-28 뿐. 배포를 바꾸는 변경 전에 먼저 고칠 것

  tenant_config {
    parameter_definition {
      name = "bucketName"
      definition {
        string_schema {
          required = true
          comment  = "Tenant content bucket tetra-storage-${var.env}-<tenant_id> (set by WF5 on the distribution tenant)"
        }
      }
    }
  }

  # 화면 · event.json — 테넌트 버킷의 events/live/<eventId>/ (router 가 /<eventId> 를 붙이고 오리진 경로가 /events/live)
  origin {
    id                       = local.origin_s3
    domain_name              = "{{bucketName}}.s3.${var.region}.amazonaws.com"
    origin_path              = "/events/live"
    origin_access_control_id = aws_cloudfront_origin_access_control.s3.id
  }

  # API — VPC Origin → 발급 ALB → 헤더 x-tetra-event-id 규칙 → 이벤트 Pod
  origin {
    id          = local.origin_api
    domain_name = data.aws_lb.issuance.dns_name
    vpc_origin_config {
      vpc_origin_id            = aws_cloudfront_vpc_origin.issuance.id
      origin_read_timeout      = 30
      origin_keepalive_timeout = 5
    }
  }

  # ① 서빙 커서 — 엣지 1초 캐시, 쿠키 · 쿼리 없음
  cache_behavior {
    path_pattern             = "/api/issuance/events/*/queue/cursor"
    target_origin_id         = local.origin_api
    viewer_protocol_policy   = "redirect-to-https"
    compress                 = true
    cache_policy_id          = aws_cloudfront_cache_policy.cursor.id
    origin_request_policy_id = aws_cloudfront_origin_request_policy.cursor.id # api-gate 헤더를 ALB 로
    allowed_methods {
      items          = ["GET", "HEAD"]
      cached_methods = ["GET", "HEAD"]
    }
    function_association {
      event_type   = "viewer-request"
      function_arn = aws_cloudfront_function.api_gate.arn
    }
  }

  # ② 그 밖의 API — 캐시 없음, Host 는 넘기지 않음(AllViewer 금지)
  cache_behavior {
    path_pattern             = "/api/*"
    target_origin_id         = local.origin_api
    viewer_protocol_policy   = "https-only"
    compress                 = true
    cache_policy_id          = data.aws_cloudfront_cache_policy.disabled.id
    origin_request_policy_id = data.aws_cloudfront_origin_request_policy.all_except_host.id
    allowed_methods {
      items          = ["GET", "HEAD", "OPTIONS", "PUT", "POST", "PATCH", "DELETE"]
      cached_methods = ["GET", "HEAD"]
    }
    function_association {
      event_type   = "viewer-request"
      function_arn = aws_cloudfront_function.api_gate.arn
    }
  }

  # ③ 기본 — 이벤트 화면 (응답 헤더 정책 없음: 화면은 /api/issuance/time(api-gate)으로 서버 시각을 보정하고, 실패하면 event.json 의 Date 만 쓴다)
  default_cache_behavior {
    target_origin_id       = local.origin_s3
    viewer_protocol_policy = "redirect-to-https"
    compress               = true
    cache_policy_id        = aws_cloudfront_cache_policy.static.id
    allowed_methods {
      items          = ["GET", "HEAD"]
      cached_methods = ["GET", "HEAD"]
    }
    function_association {
      event_type   = "viewer-request"
      function_arn = aws_cloudfront_function.router.arn
    }
  }

  # 에러는 캐시하지 않는다(최소 TTL 0만 — 페이지 · 코드 변환 없음, 403/404 → index.html 금지)
  # aws provider 버그 #48288 (수정 PR #49251 미머지, 6.70.0 까지 같음 — 2026-10-28 확인): 배포 Update 요청에서 빈 response_code ·
  #   response_page_path 를 빼고 보내 IllegalUpdate 가 난다(2026-10-20 CI apply 실패). 생성은 된다
  #   → 이 리소스의 속성을 바꾸는 MR 은 README.md "배포 속성을 바꾸는 MR" 절차로 (CLI 먼저 → plan 에 배포 변경 없음 → apply)
  # 우회하려고 블록을 지우거나 "" 를 넣지 않는다:
  #   - 지우면 에러가 CloudFront 기본 10초 캐시된다(위 TTL 0 이 사라짐)
  #   - "" 를 넣으면 요청은 통과하지만 읽을 때 null 로 돌아와 apply 뒤 inconsistent result 오류 · 매번 plan 변경
  dynamic "custom_error_response" {
    for_each = [403, 404, 500, 502, 503, 504]
    content {
      error_code            = custom_error_response.value
      error_caching_min_ttl = 0
    }
  }

  # 테넌트가 자기 인증서(*.{tenant}.tetraops.cloud)를 가진다 — 배포 자체는 기본 인증서
  viewer_certificate {
    cloudfront_default_certificate = true
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  timeouts {
    create = "40m"
    update = "40m"
    delete = "40m"
  }
}
