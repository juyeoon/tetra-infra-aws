# 경보 토픽 (2026-11-02 결정 — Slack 이 기본, 중요한 것만 메일도)
#   alarms      tetra-dev-alarms          메일 전용. 메일 대상 경보(서비스 다운 · DB 위험)만 alarm_actions 에 더한다 — 복구(OK)는 보내지 않는다
#   slack       tetra-dev-alarms-<심각도>  Slack(chatbot.tf) critical → urgent 채널, warning → warning 채널. 모든 경보가 심각도대로 하나를 alarm · ok 에 둔다
#   slack_use1  같은 이름, us-east-1       CloudFront 함수 경보(40-edge)용 — 지표가 us-east-1 에만 있어 경보도 그 리전, 토픽도 같은 리전에 둔다
# ops-workflows DLQ 경보는 아직 alarms(메일)를 쓴다 → ops-workflows MR 에서 critical 로 옮긴다

locals {
  alarm_severities = toset(["critical", "warning"])

  # 토픽 정책의 Resource — 이름으로 만든 ARN. 토픽 리소스를 참조하면 새 토픽이 생길 때까지 정책 문서를 못 읽어
  # 기존 메일 토픽 정책까지 plan 에서 "변경"으로 보인다
  alarm_topic_policy_arns = merge(
    { email = "arn:aws:sns:${var.region}:${var.account_id}:${local.name}-alarms" },
    { for s in local.alarm_severities : s => "arn:aws:sns:${var.region}:${var.account_id}:${local.name}-alarms-${s}" },
    { for s in local.alarm_severities : "${s}-use1" => "arn:aws:sns:us-east-1:${var.account_id}:${local.name}-alarms-${s}" },
  )
}

resource "aws_sns_topic" "alarms" {
  name = "${local.name}-alarms"
}

resource "aws_sns_topic" "slack" {
  for_each = local.alarm_severities
  name     = "${local.name}-alarms-${each.key}"
}

resource "aws_sns_topic" "slack_use1" {
  for_each = local.alarm_severities
  provider = aws.use1
  name     = "${local.name}-alarms-${each.key}"
}

# CloudWatch 경보 · EventBridge 가 토픽에 보낼 수 있게 (이 계정에서 온 것만) — 토픽 5개 같은 정책
# Chatbot 은 HTTPS 로 구독만 하므로 따로 허용할 것이 없다 (토픽을 KMS 로 암호화하면 키 정책이 필요해진다)
data "aws_iam_policy_document" "alarm_topic" {
  for_each = local.alarm_topic_policy_arns

  statement {
    sid       = "AllowAlarmServices"
    actions   = ["sns:Publish"]
    resources = [each.value]
    principals {
      type        = "Service"
      identifiers = ["cloudwatch.amazonaws.com", "events.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [var.account_id]
    }
  }

  statement {
    sid       = "AccountOwner"
    actions   = ["sns:Publish", "sns:Subscribe", "sns:GetTopicAttributes", "sns:SetTopicAttributes", "sns:ListSubscriptionsByTopic"]
    resources = [each.value]
    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${var.account_id}:root"]
    }
  }
}

resource "aws_sns_topic_policy" "alarms" {
  arn    = aws_sns_topic.alarms.arn
  policy = data.aws_iam_policy_document.alarm_topic["email"].json
}

resource "aws_sns_topic_policy" "slack" {
  for_each = aws_sns_topic.slack
  arn      = each.value.arn
  policy   = data.aws_iam_policy_document.alarm_topic[each.key].json
}

resource "aws_sns_topic_policy" "slack_use1" {
  for_each = aws_sns_topic.slack_use1
  provider = aws.use1
  arn      = each.value.arn
  policy   = data.aws_iam_policy_document.alarm_topic["${each.key}-use1"].json
}

# 메일 구독 — apply 후 각 주소로 온 메일에서 "Confirm subscription" 을 눌러야 받는다
# 경보 메일의 Unsubscribe 를 누르면 구독이 지워져 다음 plan 에서 다시 만들어진다
resource "aws_sns_topic_subscription" "email" {
  for_each = toset(var.alarm_emails)

  topic_arn = aws_sns_topic.alarms.arn
  protocol  = "email"
  endpoint  = each.value
}
