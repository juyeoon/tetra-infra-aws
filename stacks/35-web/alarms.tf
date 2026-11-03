# 다운 감지 경보 — Console · Portal (2026-11-02 결정)
# 받는 곳은 20-platform 토픽(alarm_topic_arns): critical · warning = Slack, email = 메일
# 메일 대상(서비스 다운: 정상 대상 0 · 배포 롤백 · 태스크 비정상 종료)만 메일 토픽을 alarm_actions(규칙은 대상)에 더한다. 복구(OK)는 Slack 만

locals {
  alarm_topics    = local.pf.alarm_topic_arns
  alarm_dashboard = "대시보드: Grafana /d/tetra-platform (pf-grafana → localhost:13000)"
}

# D1 · D2 정상 대상 0 — 3분 연속
# 지표가 비면 다운으로 본다(breaching): 태스크가 0 이면 대상이 없어 지표가 안 나올 수 있고, 지표가 끊기는 것 자체가 ALB 쪽 이상이다
# 14일 동안 결측 0분 · 최소 1(배포 61회 · RDS 정지 중 포함)이라 오탐 걱정은 작다. 재시작 한 번(2~3분)은 안 울리고 D6 이 잡는다
resource "aws_cloudwatch_metric_alarm" "healthy_hosts" {
  for_each = var.services

  alarm_name        = "${local.name}-${each.key}-healthy-hosts"
  alarm_description = "[위험·메일] ${title(each.key)} 정상 대상 0 이 3분 연속 — ${title(each.key)} 접속 불가. ${local.alarm_dashboard}"
  namespace         = "AWS/ApplicationELB"
  metric_name       = "HealthyHostCount"
  dimensions = {
    LoadBalancer = aws_lb.this[each.key].arn_suffix
    TargetGroup  = aws_lb_target_group.this[each.key].arn_suffix
  }
  statistic           = "Minimum"
  comparison_operator = "LessThanThreshold"
  threshold           = 1
  period              = 60
  evaluation_periods  = 3
  treat_missing_data  = "breaching"
  alarm_actions       = [local.alarm_topics.critical, local.alarm_topics.email]
  ok_actions          = [local.alarm_topics.critical]
}

# D3 · D4 5xx — 5분에 5건 이상이면서 2% 이상 (2% = Console TrafficRules ERROR_RATIO_DANGER, 트래픽이 아주 적어 건수 하한을 둔다)
# 5xx 지표는 0 이면 데이터가 없다 → FILL 로 0 을 채우고 SUM 으로 더한다. 요청이 없으면 비율이 비어 정상(notBreaching)
resource "aws_cloudwatch_metric_alarm" "errors_5xx" {
  for_each = var.services

  alarm_name          = "${local.name}-${each.key}-5xx"
  alarm_description   = "[주의] ${title(each.key)} 5xx 가 5분에 5건 이상이면서 2% 이상 — 일부 요청이 실패. ${local.alarm_dashboard}"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  threshold           = 1
  evaluation_periods  = 1
  treat_missing_data  = "notBreaching"
  alarm_actions       = [local.alarm_topics.warning]
  ok_actions          = [local.alarm_topics.warning]

  metric_query {
    id          = "breach"
    expression  = "IF(e >= 5 AND e / req >= 0.02, 1, 0)"
    label       = "5xx >= 5 and >= 2%"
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
        dimensions  = { LoadBalancer = aws_lb.this[each.key].arn_suffix }
        stat        = "Sum"
        period      = 300
      }
    }
  }
}

# D5 · D6 — ECS 이벤트(EventBridge) → critical + 메일. Console · Portal 서비스만
# D5: 회로 차단기는 태스크가 3개 이상 실패해야 롤백하므로 롤백 1회 = 이미 반복 실패 → 매번 보낸다
# D6: 배포 때 옛 태스크 중지는 stopCode ServiceSchedulerInitiated · "Scaling activity…", 손으로 중지는 UserInitiated 라 빠진다
#     나쁜 배포 1회 = D5 1건 + D6 실패 태스크 수만큼(3건 이상) — 묶이지 않는다
locals {
  ecs_event_rules = {
    deployment-failed = {
      description = "Console/Portal deployment failed (circuit breaker rollback) or task start impaired"
      pattern = {
        source        = ["aws.ecs"]
        "detail-type" = ["ECS Deployment State Change", "ECS Service Action"]
        resources     = [for s in aws_ecs_service.this : s.arn]
        detail = {
          eventName = ["SERVICE_DEPLOYMENT_FAILED", "SERVICE_TASK_START_IMPAIRED"]
        }
      }
    }
    task-abnormal-stop = {
      description = "Console/Portal task stopped abnormally (essential container exited, failed to start, ELB health checks)"
      pattern = {
        source        = ["aws.ecs"]
        "detail-type" = ["ECS Task State Change"]
        detail = {
          clusterArn = [aws_ecs_cluster.this.arn]
          group      = [for s in aws_ecs_service.this : "service:${s.name}"]
          lastStatus = ["STOPPED"]
          "$or" = [
            { stopCode = ["EssentialContainerExited", "TaskFailedToStart"] },
            { stoppedReason = [{ prefix = "Task failed ELB health checks" }] },
          ]
        }
      }
    }
  }
}

resource "aws_cloudwatch_event_rule" "ecs" {
  for_each = local.ecs_event_rules

  name          = "${local.name}-ecs-${each.key}"
  description   = each.value.description
  event_pattern = jsonencode(each.value.pattern)
}

resource "aws_cloudwatch_event_target" "ecs" {
  for_each = {
    for p in setproduct(keys(local.ecs_event_rules), ["slack", "email"]) : "${p[0]}-${p[1]}" => { rule = p[0], target = p[1] }
  }

  rule      = aws_cloudwatch_event_rule.ecs[each.value.rule].name
  target_id = each.value.target
  arn       = each.value.target == "slack" ? local.alarm_topics.critical : local.alarm_topics.email
}

# D7 Console 자동화 확인 오류 — AutomationAlertJob 이 회차를 통째로 건너뛸 때 남기는 ERROR 한 줄만 센다(WARN 은 안 잡음)
# 로거는 Spring Boot 기본 패턴(logger{39})으로 c.t.ops.monitoring.AutomationAlertJob 이 된다(실측). 스택 트레이스 줄은 com.tetra.ops… 라 안 걸린다
# 일치할 때만 지표가 생긴다(default_value 없음). dev RDS 를 끄면 1분마다 오류라 정지 동안 ALARM 에 머문다(결정: 받음)
resource "aws_cloudwatch_log_metric_filter" "console_automation_errors" {
  name           = "${local.name}-console-automation-check-errors"
  log_group_name = aws_cloudwatch_log_group.app["console"].name
  pattern        = "\"ERROR\" \"c.t.ops.monitoring.AutomationAlertJob\""

  metric_transformation {
    namespace = "Tetra/Console"
    name      = "AutomationCheckErrors"
    value     = "1"
  }
}

resource "aws_cloudwatch_metric_alarm" "console_automation_errors" {
  alarm_name          = "${local.name}-console-automation-check-errors"
  alarm_description   = "[위험] Console 자동화 확인(AutomationAlertJob, 1분 주기)이 오류로 회차를 건너뜀 — DLQ · 단계 지연 알림이 안 만들어짐. ${local.alarm_dashboard}"
  namespace           = aws_cloudwatch_log_metric_filter.console_automation_errors.metric_transformation[0].namespace
  metric_name         = aws_cloudwatch_log_metric_filter.console_automation_errors.metric_transformation[0].name
  statistic           = "Sum"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  threshold           = 1
  period              = 300
  evaluation_periods  = 1
  treat_missing_data  = "notBreaching"
  alarm_actions       = [local.alarm_topics.critical]
  ok_actions          = [local.alarm_topics.critical]
}

# 감사 로그 Firehose(audit_logs.tf) S3 전달 밀림 — 가장 오래된 레코드 나이가 버퍼(900초)의 2배를 넘으면 S3 에 못 쓰고 있는 것(권한 · 버킷)
# S3 전달이 실패하면 Firehose 는 최대 24시간 재시도하며 쌓아 두므로(그 뒤엔 버린다) 나이가 계속 는다. 감사 줄이 없어 지표가 비면 정상(notBreaching)
# 파티션 키 실패(audit-errors/ 로 간 레코드)는 전달 성공이라 이 경보에 안 잡힌다 → 아래 audit_firehose_partitioning
resource "aws_cloudwatch_metric_alarm" "audit_firehose_freshness" {
  alarm_name          = "${local.name}-audit-firehose-freshness"
  alarm_description   = "[주의] 감사 로그 Firehose(${aws_kinesis_firehose_delivery_stream.audit.name}) S3 전달이 30분 넘게 밀림 — 감사 기록이 감사 버킷에 안 쌓임. 오류 로그: ${aws_cloudwatch_log_group.firehose_audit.name}"
  namespace           = "AWS/Firehose"
  metric_name         = "DeliveryToS3.DataFreshness"
  dimensions          = { DeliveryStreamName = aws_kinesis_firehose_delivery_stream.audit.name }
  statistic           = "Maximum"
  comparison_operator = "GreaterThanThreshold"
  threshold           = 1800
  period              = 300
  evaluation_periods  = 2
  treat_missing_data  = "notBreaching"
  alarm_actions       = [local.alarm_topics.warning]
  ok_actions          = [local.alarm_topics.warning]
}

# 감사 로그 Firehose 파티셔닝 실패 — 레코드가 audit-logs/ 대신 audit-errors/ 로 감(JSON 아님 · 파티션 키 못 뽑음). 이걸 세는 Firehose 지표가 없어 오류 로그 줄을 센다
# 오류 로그 한 줄 = JSON 하나 {"…","errorCode":"DynamicPartitioning.MetadataExtractionFailed"}(11-03 실측). 따옴표 안 * 는 와일드카드(test-metric-filter 로 확인)
# 실패가 많으면 Firehose 가 오류 로그를 표본만 남긴다(문서) → 건수는 하한. 구독 필터를 만들거나 바꿀 때 오는 제어 메시지(평문)도 1건 남는다
resource "aws_cloudwatch_log_metric_filter" "audit_firehose_partitioning" {
  name           = "${local.name}-audit-firehose-partitioning-errors"
  log_group_name = aws_cloudwatch_log_group.firehose_audit.name
  pattern        = "{ $.errorCode = \"DynamicPartitioning.*\" }"

  metric_transformation {
    namespace = "Tetra/Audit"
    name      = "FirehosePartitioningErrors"
    value     = "1"
  }
}

resource "aws_cloudwatch_metric_alarm" "audit_firehose_partitioning" {
  alarm_name          = "${local.name}-audit-firehose-partitioning-errors"
  alarm_description   = "[주의] 감사 로그 Firehose(${aws_kinesis_firehose_delivery_stream.audit.name}) 파티셔닝 실패 — 감사 기록이 audit-logs/ 대신 audit-errors/ 로 감. 구독 필터를 만들거나 바꾸면 제어 메시지로 1건 울릴 수 있음(정상). 오류 로그: ${aws_cloudwatch_log_group.firehose_audit.name}"
  namespace           = aws_cloudwatch_log_metric_filter.audit_firehose_partitioning.metric_transformation[0].namespace
  metric_name         = aws_cloudwatch_log_metric_filter.audit_firehose_partitioning.metric_transformation[0].name
  statistic           = "Sum"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  threshold           = 1
  period              = 300
  evaluation_periods  = 1
  treat_missing_data  = "notBreaching"
  alarm_actions       = [local.alarm_topics.warning]
  ok_actions          = [local.alarm_topics.warning]
}
