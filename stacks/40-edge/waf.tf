# WAF — CloudFront 범위라 us-east-1 (D16 · 플랜 4-7). 모든 테넌트 공통.
# waf_block = false 동안은 전 규칙 Count(기록만) — 실제 트래픽 · 부하 테스트를 본 뒤 차단으로
locals {
  managed_rules = {
    "AWSManagedRulesCommonRuleSet"          = 10
    "AWSManagedRulesKnownBadInputsRuleSet"  = 20
    "AWSManagedRulesAmazonIpReputationList" = 30
  }
  # 레이트 리밋은 캐시되지 않는 경로에만: 세션 발급 · 번호표 · claim (커서 · 정적 파일 제외)
  rate_limited_paths = {
    "/api/issuance/session" = "STARTS_WITH"
    "/ticket"               = "ENDS_WITH"
    "/coupons/claim"        = "ENDS_WITH"
  }
}

resource "aws_wafv2_web_acl" "edge" {
  region      = "us-east-1"
  name        = "${local.name}-edge"
  description = "Tetra issuance events - CloudFront multi-tenant distribution, shared" # 허용: 영문 · 숫자 · _+=:#@/-,. · 공백 (괄호 · 한글 불가)
  scope       = "CLOUDFRONT"

  default_action {
    allow {}
  }

  dynamic "rule" {
    for_each = local.managed_rules
    content {
      name     = rule.key
      priority = rule.value
      override_action {
        dynamic "none" {
          for_each = var.waf_block ? [1] : []
          content {}
        }
        dynamic "count" {
          for_each = var.waf_block ? [] : [1]
          content {}
        }
      }
      statement {
        managed_rule_group_statement {
          vendor_name = "AWS"
          name        = rule.key
        }
      }
      visibility_config {
        cloudwatch_metrics_enabled = true
        metric_name                = "${local.name}-edge-${rule.key}"
        sampled_requests_enabled   = true
      }
    }
  }

  rule {
    name     = "rate-limit-per-ip"
    priority = 40
    action {
      dynamic "block" {
        for_each = var.waf_block ? [1] : []
        content {}
      }
      dynamic "count" {
        for_each = var.waf_block ? [] : [1]
        content {}
      }
    }
    statement {
      rate_based_statement {
        limit                 = var.waf_rate_limit
        aggregate_key_type    = "IP"
        evaluation_window_sec = 300
        scope_down_statement {
          or_statement {
            dynamic "statement" {
              for_each = local.rate_limited_paths
              content {
                byte_match_statement {
                  search_string         = statement.key
                  positional_constraint = statement.value
                  field_to_match {
                    uri_path {}
                  }
                  text_transformation {
                    priority = 0
                    type     = "NONE"
                  }
                }
              }
            }
          }
        }
      }
    }
    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "${local.name}-edge-rate-limit"
      sampled_requests_enabled   = true
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "${local.name}-edge"
    sampled_requests_enabled   = true
  }
}
