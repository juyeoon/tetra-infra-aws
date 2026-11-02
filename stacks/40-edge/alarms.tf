# 발급 · 엣지 경보 (2026-11-02 결정) — 받는 곳은 20-platform 토픽. 둘 다 Slack critical 만(메일 없음), 복구(OK)도 Slack
# 서울 경보는 alarm_topic_arns, us-east-1 경보는 alarm_topic_arns_use1 (CloudFront 함수 지표가 us-east-1 에만 있다)
# 경보만 더한다 — 배포 · 함수 리소스는 이름만 읽는다(배포가 바뀌면 provider 버그 #48288 로 apply 가 실패 — distribution.tf)

locals {
  alarm_topics      = data.terraform_remote_state.platform.outputs.alarm_topic_arns
  alarm_topics_use1 = data.terraform_remote_state.platform.outputs.alarm_topic_arns_use1
  alarm_dashboard   = "대시보드: Grafana /d/tetra-event-infra (pf-grafana → localhost:13000)"
}

# 발급 ALB 5xx — 5분에 10건 이상이면서 2% 이상 (35-web D3 · D4 와 같은 식, 2% = Console TrafficRules ERROR_RATIO_DANGER)
# 이벤트별 5xx · p95 는 Prometheus 규칙이 맡고, 이 경보는 ALB 전체(대상 없음 · 응답 없음 502 · 503 · 504 + 앱 5xx)를 본다
# 이벤트가 없을 때는 대상 그룹이 없고 리스너 기본 동작이 404 고정 응답이라 5xx 가 생기지 않는다
# ALB 는 LBC(ingress-keeper)가 만든다 — 다시 만들어지면 arn_suffix 가 바뀌어 40-edge 를 다시 apply 해야 새 ALB 를 본다(그 전까지는 조용히 OK)
resource "aws_cloudwatch_metric_alarm" "issuance_alb_5xx" {
  alarm_name          = "${local.name}-issuance-alb-5xx"
  alarm_description   = "[위험] 발급 ALB 5xx 가 5분에 10건 이상이면서 2% 이상 — 이벤트 입장 · 발급 요청이 실패. ${local.alarm_dashboard}"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  threshold           = 1
  evaluation_periods  = 1
  treat_missing_data  = "notBreaching"
  alarm_actions       = [local.alarm_topics.critical]
  ok_actions          = [local.alarm_topics.critical]

  metric_query {
    id          = "breach"
    expression  = "IF(e >= 10 AND e / req >= 0.02, 1, 0)"
    label       = "5xx >= 10 and >= 2%"
    return_data = true
  }

  metric_query {
    id         = "e"
    expression = "SUM([FILL(elb, 0), FILL(target, 0)])"
    label      = "5xx (ALB + app)"
  }

  dynamic "metric_query" {
    for_each = { elb = "HTTPCode_ELB_5XX_Count", target = "HTTPCode_Target_5XX_Count", req = "RequestCount" }
    content {
      id = metric_query.key
      metric {
        namespace   = "AWS/ApplicationELB"
        metric_name = metric_query.value
        dimensions  = { LoadBalancer = data.aws_lb.issuance.arn_suffix }
        stat        = "Sum"
        period      = 300
      }
    }
  }
}

# api-gate · router (CloudFront Functions, 모든 테넌트 공용) — 실행 오류 · 검증 오류 · 스로틀이 한 건이라도 나면 그 요청은 실패한다
# 세 지표는 0 이면 데이터가 없다(14일 동안 한 번도 안 생김) → FILL 로 0 을 채워 더한다
# us-east-1 은 이 스택 방식대로 리소스의 region 인자로 만든다(provider.tf)
resource "aws_cloudwatch_metric_alarm" "function_errors" {
  for_each = {
    api-gate = aws_cloudfront_function.api_gate.name
    router   = aws_cloudfront_function.router.name
  }
  region = "us-east-1"

  alarm_name          = "${local.name}-${each.key}-function-errors"
  alarm_description   = "[위험] ${each.key}(CloudFront Function, 모든 이벤트 공용) 실행 오류 · 검증 오류 · 스로틀 발생 — 그 요청이 실패(이벤트 페이지 · 입장 불가). ${local.alarm_dashboard}"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  threshold           = 1
  evaluation_periods  = 1
  treat_missing_data  = "notBreaching"
  alarm_actions       = [local.alarm_topics_use1.critical]
  ok_actions          = [local.alarm_topics_use1.critical]

  metric_query {
    id          = "errors"
    expression  = "SUM([FILL(execution, 0), FILL(validation, 0), FILL(throttles, 0)])"
    label       = "execution + validation errors + throttles"
    return_data = true
  }

  dynamic "metric_query" {
    for_each = { execution = "FunctionExecutionErrors", validation = "FunctionValidationErrors", throttles = "FunctionThrottles" }
    content {
      id = metric_query.key
      metric {
        namespace   = "AWS/CloudFront"
        metric_name = metric_query.value
        dimensions  = { FunctionName = each.value, Region = "Global" }
        stat        = "Sum"
        period      = 300
      }
    }
  }
}
