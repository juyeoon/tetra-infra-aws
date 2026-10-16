# 경보 토픽 — RDS · ALB · ECS · SQS DLQ · Step Functions 경보가 여기로 온다 (플랜 3-2 관측 행)

resource "aws_sns_topic" "alarms" {
  name = "${local.name}-alarms"
}

# CloudWatch 경보 · EventBridge 가 이 토픽에 보낼 수 있게 (이 계정에서 온 것만)
data "aws_iam_policy_document" "alarms" {
  statement {
    sid       = "AllowAlarmServices"
    actions   = ["sns:Publish"]
    resources = [aws_sns_topic.alarms.arn]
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
    resources = [aws_sns_topic.alarms.arn]
    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${var.account_id}:root"]
    }
  }
}

resource "aws_sns_topic_policy" "alarms" {
  arn    = aws_sns_topic.alarms.arn
  policy = data.aws_iam_policy_document.alarms.json
}

# 메일 구독 — apply 후 각 주소로 온 메일에서 "Confirm subscription" 을 눌러야 받는다
# 경보 메일의 Unsubscribe 를 누르면 구독이 지워져 다음 plan 에서 다시 만들어진다
resource "aws_sns_topic_subscription" "email" {
  for_each = toset(var.alarm_emails)

  topic_arn = aws_sns_topic.alarms.arn
  protocol  = "email"
  endpoint  = each.value
}
