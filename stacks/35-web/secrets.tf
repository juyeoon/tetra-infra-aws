# 앱 비밀값 금고 (2026-10-19) — JWT 서명 키 · 가입 메일 링크 서명 키
# Terraform 은 빈 금고만 만든다. 값은 사람이 런북 8-5 절차로 넣는다(state 에 비밀값을 남기지 않음 — 20-platform db 금고와 같은 원칙).
# 값이 없으면 태스크가 뜨지 않는다(ResourceInitializationError) → 첫 앱 배포 전에 넣는다.

resource "aws_secretsmanager_secret" "app" {
  for_each                = var.app_secrets
  name                    = each.value
  description             = "Tetra ${each.key} app secret (JSON) — value set by hand, see runbook 8-5"
  recovery_window_in_days = 7
}
