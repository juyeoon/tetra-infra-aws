# DB 계정 비밀번호 빈 칸 — 값은 5단계에서 계정을 만들며 손으로 넣는다 (Terraform 에 비밀값을 두지 않음)
# 마스터 계정 비밀번호는 RDS 가 따로 만든다 (manage_master_user_password)
resource "aws_secretsmanager_secret" "db" {
  for_each = var.db_secret_names

  name                    = each.value
  description             = "DB account password - ${each.key} (value set manually)"
  recovery_window_in_days = 7
}
