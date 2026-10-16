# 뒤 스택이 terraform_remote_state 로 읽는 값
# logs_bucket · alarms_topic_arn · ses_domain 은 JYP(ops-workflows)와 약속한 이름 — 바꾸면 인수인계 문서도 같이 고친다

output "logs_bucket" {
  value = aws_s3_bucket.logs.bucket
}

output "alarms_topic_arn" {
  value = aws_sns_topic.alarms.arn
}

output "ses_domain" {
  value = aws_sesv2_email_identity.issuance.email_identity
}

output "ecr_repository_urls" {
  value = { for k, r in aws_ecr_repository.this : k => r.repository_url }
}

output "rds_address" {
  value = aws_db_instance.this.address
}

output "rds_port" {
  value = aws_db_instance.this.port
}

output "rds_security_group_id" {
  description = "30-eks · 35-web 이 'RDS ← 노드/태스크' 규칙을 붙일 대상"
  value       = aws_security_group.rds.id
}

output "rds_master_secret_arn" {
  description = "마스터 비밀번호(AWS 관리) — 5단계 스키마 작업 때 사용"
  value       = aws_db_instance.this.master_user_secret[0].secret_arn
}

output "db_secret_arns" {
  value = { for k, s in aws_secretsmanager_secret.db : k => s.arn }
}
