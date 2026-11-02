# 앱 비밀값 금고 (2026-10-19) — JWT 서명 키 · 가입 메일 링크 서명 키
# Terraform 은 빈 금고만 만든다. 값은 사람이 런북 8-5 절차로 넣는다(state 에 비밀값을 남기지 않음 — 20-platform db 금고와 같은 원칙).
# 값이 없으면 태스크가 뜨지 않는다(ResourceInitializationError) → 첫 앱 배포 전에 넣는다.

resource "aws_secretsmanager_secret" "app" {
  for_each                = var.app_secrets
  name                    = each.value
  description             = "Tetra ${each.key} app secret (JSON) — value set by hand, see runbook 8-5"
  recovery_window_in_days = 7
}

# 사람이 Terraform 밖에서 만든 금고 (2026-11-02, Console Slack 봇 토큰) — 이름으로 ARN 만 조회한다.
# import 하지 않는다: data 소스는 메타데이터(DescribeSecret)만 읽어 값이 state 에 들어가지 않고, 계정 ID 를 코드에 적지 않는다.
# 금고가 없으면 plan 이 실패한다 → 금고를 먼저 만든다.
data "aws_secretsmanager_secret" "external" {
  for_each = var.external_app_secrets
  name     = each.value
}

locals {
  # services.*.app_secrets 의 "<금고 키>" → ARN (이 스택이 만든 금고 + 밖에서 만든 금고). 키가 겹치지 않게 variables.tf 에서 막는다
  app_secret_arns = merge(
    { for k, s in aws_secretsmanager_secret.app : k => s.arn },
    { for k, s in data.aws_secretsmanager_secret.external : k => s.arn },
  )
}
