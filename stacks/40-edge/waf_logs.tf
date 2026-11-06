# WAF 로그 — CloudFront 범위 WAF 는 로그 그룹도 us-east-1 이고 이름이 aws-waf-logs- 로 시작해야 한다
#   WAF 가 Count 모드라 지표(CountedRequests)는 "몇 건 걸렸나"만 알려준다 — 어떤 요청이 어느 규칙에 걸렸는지(오탐 판단)는 로그에만 남는다.
#   2026-11-06 부하 시험 중 drs 가 CLI 로 먼저 켰다 → 코드로 가져온다(import). 이미 있어서 import 블록 없이 apply 하면 "이미 있음" 으로 실패한다.
#
#   로그량을 줄이려고 Count · Block 에 걸린 요청만 남긴다(DROP 이 기본, KEEP 조건). 전체 요청을 남기면 5만 시험 한 번에 수백만 건이다.
#   민감 정보는 가린다 — 세션 URL 의 쿼리(JWT) · Cookie · Authorization (CloudFront 접근 로그 logs.tf 와 같은 원칙).
#   보관 30일 — dev. 운영에서 늘린다(Portal WAF 는 365일).
resource "aws_cloudwatch_log_group" "waf" {
  region            = "us-east-1"
  name              = "aws-waf-logs-${local.name}-edge"
  retention_in_days = 30
}

import {
  to = aws_cloudwatch_log_group.waf
  id = "aws-waf-logs-tetra-dev-edge@us-east-1" # region 인자가 us-east-1 인 리소스는 <id>@<리전> 으로 가져온다 (기본 리전인 서울에서 찾으면 "non-existent")
}

resource "aws_wafv2_web_acl_logging_configuration" "edge" {
  region                  = "us-east-1"
  resource_arn            = aws_wafv2_web_acl.edge.arn
  log_destination_configs = [aws_cloudwatch_log_group.waf.arn]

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
  redacted_fields {
    query_string {}
  }

  logging_filter {
    default_behavior = "DROP"
    filter {
      behavior    = "KEEP"
      requirement = "MEETS_ANY"
      condition {
        action_condition {
          action = "COUNT"
        }
      }
      condition {
        action_condition {
          action = "BLOCK"
        }
      }
    }
  }
}

import {
  to = aws_wafv2_web_acl_logging_configuration.edge
  id = "arn:aws:wafv2:us-east-1:261806339876:global/webacl/tetra-dev-edge/61a4c5f9-3287-47bb-b850-7208bd2b66b0@us-east-1"
}
