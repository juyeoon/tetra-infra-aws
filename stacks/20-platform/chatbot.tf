# Slack 경보 — AWS Chatbot(Amazon Q Developer in chat applications) (2026-11-02)
# 워크스페이스 연결(OAuth)은 사람이 콘솔에서 한다 — Terraform 은 채널 구성 · 역할만. 채널에는 앱(@Amazon Q)을 먼저 초대해 둔다
# 채널 구성 하나에 서울 · us-east-1 토픽을 같이 붙인다 (sns.tf)

# 채널 역할 = 가드레일 = CloudWatch 읽기만 (Chatbot 문서의 Notification permissions 정책과 같음 — 경보 알림 · 그래프에 필요한 최소)
# 가드레일을 비우면 AdministratorAccess 가 붙는다. 채널에서 @aws 명령으로 할 수 있는 일 = 역할 ∩ 가드레일 → CloudWatch 조회 말고는 거부
# logs 읽기는 주지 않는다 — 알림의 "Show logs" 는 안 되지만, WAF 로그에 가입 메일 링크가 남아 있어 채널에서 못 읽게 한다
data "aws_iam_policy_document" "chatbot_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["chatbot.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "chatbot" {
  name               = "${local.name}-chatbot"
  assume_role_policy = data.aws_iam_policy_document.chatbot_assume.json
}

data "aws_iam_policy_document" "chatbot" {
  statement {
    actions   = ["cloudwatch:Describe*", "cloudwatch:Get*", "cloudwatch:List*"]
    resources = ["*"]
  }
}

resource "aws_iam_policy" "chatbot" {
  name   = "${local.name}-chatbot"
  policy = data.aws_iam_policy_document.chatbot.json
}

resource "aws_iam_role_policy_attachment" "chatbot" {
  role       = aws_iam_role.chatbot.name
  policy_arn = aws_iam_policy.chatbot.arn
}

# Chatbot API 는 서울 · us-east-1 에 엔드포인트가 없다(us-east-2 · us-west-2 등만) → region = "us-east-2". 구성 자체는 전역이다
# configuration_name 은 바꾸면 교체된다. 첫 구성을 만들 때 서비스 연결 역할(AWSServiceRoleForAWSChatbot)이 함께 생긴다
resource "aws_chatbot_slack_channel_configuration" "alarms" {
  for_each = local.alarm_severities
  region   = "us-east-2"

  configuration_name    = "${local.name}-alarms-${each.key}"
  iam_role_arn          = aws_iam_role.chatbot.arn
  guardrail_policy_arns = [aws_iam_policy.chatbot.arn]
  slack_team_id         = var.chatbot_slack.team_id
  slack_channel_id      = var.chatbot_slack.channels[each.key]
  sns_topic_arns        = [aws_sns_topic.slack[each.key].arn, aws_sns_topic.slack_use1[each.key].arn]
  logging_level         = "ERROR" # 전달 실패를 볼 곳 — CloudWatch Logs (Chatbot 이 로그 그룹을 만든다)
}
