# WAF (서울, REGIONAL) — 공개 서비스(Portal) ALB 에만. Console 은 인터넷에 없어서 없음 (런북 8-0, 플랜 4-6절)
# 관리형 규칙 3개는 Block, IP당 레이트 리밋은 처음엔 Count 로 값을 관찰한다 (D16 과 같은 방식)

resource "aws_wafv2_web_acl" "public" {
  name  = "${local.name}-web"
  scope = "REGIONAL"

  default_action {
    allow {}
  }

  rule {
    name     = "aws-common"
    priority = 10
    override_action {
      none {}
    }
    statement {
      managed_rule_group_statement {
        vendor_name = "AWS"
        name        = "AWSManagedRulesCommonRuleSet"

        # 본문 8KB 초과를 막는 규칙 — 배너 이미지 업로드(multipart)가 걸리므로 기록만
        rule_action_override {
          name = "SizeRestrictions_BODY"
          action_to_use {
            count {}
          }
        }
      }
    }
    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "aws-common"
      sampled_requests_enabled   = true
    }
  }

  rule {
    name     = "aws-known-bad-inputs"
    priority = 20
    override_action {
      none {}
    }
    statement {
      managed_rule_group_statement {
        vendor_name = "AWS"
        name        = "AWSManagedRulesKnownBadInputsRuleSet"
      }
    }
    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "aws-known-bad-inputs"
      sampled_requests_enabled   = true
    }
  }

  rule {
    name     = "aws-ip-reputation"
    priority = 30
    override_action {
      none {}
    }
    statement {
      managed_rule_group_statement {
        vendor_name = "AWS"
        name        = "AWSManagedRulesAmazonIpReputationList"
      }
    }
    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "aws-ip-reputation"
      sampled_requests_enabled   = true
    }
  }

  rule {
    name     = "rate-limit-per-ip"
    priority = 40
    action {
      dynamic "count" {
        for_each = var.waf_rate_limit_block ? [] : [1]
        content {}
      }
      dynamic "block" {
        for_each = var.waf_rate_limit_block ? [1] : []
        content {}
      }
    }
    statement {
      rate_based_statement {
        limit              = var.waf_rate_limit
        aggregate_key_type = "IP"
      }
    }
    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "rate-limit-per-ip"
      sampled_requests_enabled   = true
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "${local.name}-web"
    sampled_requests_enabled   = true
  }
}

resource "aws_wafv2_web_acl_association" "public" {
  for_each     = { for k, s in var.services : k => s if s.public }
  resource_arn = aws_lb.this[each.key].arn
  web_acl_arn  = aws_wafv2_web_acl.public.arn
}

# WAF 로그 — 로그 그룹 이름은 aws-waf-logs- 로 시작해야 한다
resource "aws_cloudwatch_log_group" "waf" {
  name              = "aws-waf-logs-${local.name}-web"
  retention_in_days = module.retention.days.waf # 365 — 11-04 적용. 남은 비밀번호 설정 링크 2건(10-23 · 24)은 만료·사용으로 무효라 1년 남아도 됨 (modules/log-retention)
}

resource "aws_wafv2_web_acl_logging_configuration" "public" {
  resource_arn            = aws_wafv2_web_acl.public.arn
  log_destination_configs = [aws_cloudwatch_log_group.waf.arn]

  # 로그인 쿠키 · 토큰은 로그에 남기지 않는다
  redacted_fields {
    single_header {
      name = "authorization"
    }
  }
  redacted_fields {
    single_header {
      name = "cookie"
    }
  }
  # 비밀번호 설정 링크(?t=…&exp=…&sig=…)가 쿼리로 남는다 — 쿼리 전체를 가린다 (블록 하나에 한 종류)
  redacted_fields {
    query_string {}
  }
}
