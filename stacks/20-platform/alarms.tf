# RDS 경보 (2026-11-02 결정) — 받는 곳은 sns.tf 토픽
# 심각도 토픽(Slack)을 alarm · ok 에 두고, 메일 대상(DB 위험: 남은 공간 · 연결 · 장애 이벤트)만 메일 토픽을 alarm_actions 에 더한다
# dev RDS 를 꺼 둔 동안(최대 약 16시간)은 지표가 비어 정상으로 본다(notBreaching)

locals {
  # Performance Insights db.Users.max_connections 실측 (2026-11-02) — 파라미터 {DBInstanceClassMemory/12582880}, 인스턴스 크기를 바꾸면 같이
  rds_max_connections = 630
  # 536 — 대시보드 RDS_CONN_DANGER(85%)와 같게
  rds_conn_danger = ceil(local.rds_max_connections * 0.85)

  alarm_dashboard = "대시보드: Grafana /d/tetra-platform (pf-grafana → localhost:13000)"

  rds_alarms = {
    cpu = {
      description = "[주의] RDS CPU 5분 연속 80% 이상 — 쿼리가 느려질 수 있음"
      metric      = "CPUUtilization"
      statistic   = "Average"
      comparison  = "GreaterThanOrEqualToThreshold"
      threshold   = 80 # Console TrafficRules RDS_CPU_WARN_PERCENT
      period      = 60
      periods     = 5
      severity    = "warning"
      email       = false
    }
    free-storage = {
      description = "[위험·메일] RDS 남은 공간 5GiB 미만 — 자동 확장(상한 ${var.rds.max_allocated_storage}GiB)이 안 됐거나 상한에 닿음"
      metric      = "FreeStorageSpace"
      statistic   = "Minimum"
      comparison  = "LessThanThreshold"
      threshold   = 5 * 1024 * 1024 * 1024 # 5GiB (바이트) — 할당 50GiB 의 10%, 자동 확장이 시작되는 지점
      period      = 300
      periods     = 1
      severity    = "critical"
      email       = true
    }
    connections = {
      description = "[위험·메일] RDS 연결 5분 연속 ${local.rds_conn_danger} 이상 (max_connections ${local.rds_max_connections} 의 85%) — 곧 새 연결이 거부됨"
      metric      = "DatabaseConnections"
      statistic   = "Maximum"
      comparison  = "GreaterThanOrEqualToThreshold"
      threshold   = local.rds_conn_danger
      period      = 60
      periods     = 5
      severity    = "critical"
      email       = true
    }
  }
}

resource "aws_cloudwatch_metric_alarm" "rds" {
  for_each = local.rds_alarms

  alarm_name          = "${local.name}-rds-${each.key}"
  alarm_description   = "${each.value.description}. ${local.alarm_dashboard}"
  namespace           = "AWS/RDS"
  metric_name         = each.value.metric
  dimensions          = { DBInstanceIdentifier = aws_db_instance.this.identifier }
  statistic           = each.value.statistic
  comparison_operator = each.value.comparison
  threshold           = each.value.threshold
  period              = each.value.period
  evaluation_periods  = each.value.periods
  treat_missing_data  = "notBreaching"
  alarm_actions       = concat([aws_sns_topic.slack[each.value.severity].arn], each.value.email ? [aws_sns_topic.alarms.arn] : [])
  ok_actions          = [aws_sns_topic.slack[each.value.severity].arn]
}

# RDS 장애 이벤트 → critical + 메일. 이벤트 구독(RDS 가 SNS 에 직접 보내는 형식)은 Chatbot 이 표시하지 못해 EventBridge 로 받는다
# 범주는 failure · failover · low storage 만. availability(재시작 · 종료)는 dev 정지 · 시작 때마다 나와(14일 43건) 넣지 않는다
resource "aws_cloudwatch_event_rule" "rds_failure" {
  name        = "${local.name}-rds-failure-events"
  description = "RDS failure, failover and low storage events to Slack critical and mail"
  event_pattern = jsonencode({
    source        = ["aws.rds"]
    "detail-type" = ["RDS DB Instance Event"]
    detail = {
      SourceIdentifier = [aws_db_instance.this.identifier]
      EventCategories  = ["failure", "failover", "low storage"]
    }
  })
}

resource "aws_cloudwatch_event_target" "rds_failure" {
  for_each = {
    slack = aws_sns_topic.slack["critical"].arn
    email = aws_sns_topic.alarms.arn
  }

  rule      = aws_cloudwatch_event_rule.rds_failure.name
  target_id = each.key
  arn       = each.value
}
