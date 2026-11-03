# 클러스터 안 앱의 비밀값 금고 (2026-10-28) — Grafana 관리자 계정 · Alertmanager Slack 봇 토큰
# Terraform 은 빈 금고만 만든다. 값은 사람이 넣는다(state 에 비밀값을 남기지 않음 — 20-platform db · 35-web 앱 금고와 같은 원칙).
# External Secrets 가 읽어 클러스터 Secret 으로 만든다 → 이름은 eso_secret_prefixes 안이어야 한다 (pod_identity.tf)

resource "aws_secretsmanager_secret" "cluster" {
  for_each                = var.cluster_secrets
  name                    = each.value
  description             = "Tetra ${each.key} in-cluster secret (JSON) — value set by hand, read by External Secrets"
  recovery_window_in_days = 7
}
