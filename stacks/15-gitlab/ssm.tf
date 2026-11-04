# SSM Session Manager 설정 (플랜 10-1절)

resource "aws_cloudwatch_log_group" "ssm_sessions" {
  name              = "/tetra/${var.env}/ssm-sessions"
  retention_in_days = module.retention.days.ssm_sessions
}

# 이 이름의 문서가 "세션 관리자 기본 설정"이다 — 이 리전의 모든 셸 세션에 적용된다
# 셸 세션 입력·출력을 CloudWatch 에 남긴다 (포트 포워딩 세션은 내용이 기록되지 않고 시작·종료만 CloudTrail 에 남는다)
resource "aws_ssm_document" "session_preferences" {
  name            = "SSM-SessionManagerRunShell"
  document_type   = "Session"
  document_format = "JSON"

  content = jsonencode({
    schemaVersion = "1.0"
    description   = "Session Manager preferences - tetra"
    sessionType   = "Standard_Stream"
    inputs = {
      cloudWatchLogGroupName      = aws_cloudwatch_log_group.ssm_sessions.name
      cloudWatchEncryptionEnabled = false
      cloudWatchStreamingEnabled  = true
      s3BucketName                = ""
      s3EncryptionEnabled         = false
      idleSessionTimeout          = "20"
      runAsEnabled                = false
      runAsDefaultUser            = ""
      shellProfile = {
        linux   = ""
        windows = ""
      }
    }
  })
}

# 운영자용 정책 — 중계 인스턴스로 포트 포워딩 + 4대 셸 접속, MFA 필수
# 사용자·그룹에 붙이는 일은 계정 관리자 몫이라 여기서는 정책만 만든다 (교육용 계정의 sesac 사용자는 이미 넓은 권한)
data "aws_iam_policy_document" "operator" {
  statement {
    sid     = "PortForwardViaRelay"
    actions = ["ssm:StartSession"]
    resources = [
      aws_instance.this["ssm-relay"].arn,
      "arn:aws:ssm:${var.region}::document/AWS-StartPortForwardingSessionToRemoteHost",
      "arn:aws:ssm:${var.region}::document/AWS-StartPortForwardingSession",
    ]
    condition {
      test     = "BoolIfExists"
      variable = "aws:MultiFactorAuthPresent"
      values   = ["true"]
    }
  }

  statement {
    sid     = "ShellToTetraInstances"
    actions = ["ssm:StartSession"]
    resources = concat(
      [for i in aws_instance.this : i.arn],
      ["arn:aws:ssm:${var.region}:${var.account_id}:document/SSM-SessionManagerRunShell"],
    )
    condition {
      test     = "BoolIfExists"
      variable = "aws:MultiFactorAuthPresent"
      values   = ["true"]
    }
  }

  statement {
    sid       = "ManageOwnSessions"
    actions   = ["ssm:ResumeSession", "ssm:TerminateSession"]
    resources = ["arn:aws:ssm:*:*:session/$${aws:username}-*"]
  }

  statement {
    sid       = "Describe"
    actions   = ["ssm:DescribeSessions", "ssm:GetConnectionStatus", "ssm:DescribeInstanceInformation", "ec2:DescribeInstances"]
    resources = ["*"]
  }
}

resource "aws_iam_policy" "operator" {
  name        = "${local.name}-operator-ssm"
  description = "Operators: SSM port forwarding via relay and shell to tetra instances (MFA required)"
  policy      = data.aws_iam_policy_document.operator.json
}
