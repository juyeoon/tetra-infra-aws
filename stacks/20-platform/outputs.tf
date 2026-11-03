# 뒤 스택이 terraform_remote_state 로 읽는 값
# logs_bucket · alarms_topic_arn · ses_domain 은 JYP(ops-workflows)와 약속한 이름 — 바꾸면 인수인계 문서도 같이 고친다

output "logs_bucket" {
  value = aws_s3_bucket.logs.bucket
}

output "alarms_topic_arn" {
  description = "메일 전용 토픽 tetra-dev-alarms (2026-11-02 부터) — ops-workflows DLQ 경보가 아직 쓴다. 새 경보는 alarm_topic_arns"
  value       = aws_sns_topic.alarms.arn
}

output "alarm_topic_arns" {
  description = "경보 토픽(서울) — critical · warning = Slack, email = 메일. alarm_actions 는 심각도 하나(메일 대상이면 + email), ok_actions 는 Slack 만. 로그 세션 Firehose 실패 경보는 warning"
  value = {
    critical = aws_sns_topic.slack["critical"].arn
    warning  = aws_sns_topic.slack["warning"].arn
    email    = aws_sns_topic.alarms.arn
  }
}

output "alarm_topic_arns_use1" {
  description = "경보 토픽(us-east-1) — CloudFront 함수 경보(40-edge)용. Slack 만"
  value       = { for k, t in aws_sns_topic.slack_use1 : k => t.arn }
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

# 보관 로그 버킷 (log_buckets.tf)
output "audit_bucket" {
  description = "감사 로그 — audit-logs/ · audit-errors/ 2년. CloudTrail 이 객체 읽기 · 쓰기 · 삭제를 기록한다"
  value       = { name = aws_s3_bucket.log_bucket["audit"].bucket, arn = aws_s3_bucket.log_bucket["audit"].arn }
}

output "operator_logs_bucket" {
  description = "운영자 리포트 — reports/ 2년 (Console)"
  value       = { name = aws_s3_bucket.log_bucket["operator_logs"].bucket, arn = aws_s3_bucket.log_bucket["operator_logs"].arn }
}

output "cloudtrail_bucket" {
  value = { name = aws_s3_bucket.log_bucket["cloudtrail"].bucket, arn = aws_s3_bucket.log_bucket["cloudtrail"].arn }
}

output "loki_bucket" {
  description = "Loki 청크 · 인덱스 — 30-eks Pod Identity 역할 권한 대상"
  value       = { name = aws_s3_bucket.log_bucket["loki"].bucket, arn = aws_s3_bucket.log_bucket["loki"].arn }
}

output "log_retention_days" {
  description = "로그 보관 기간 한 표(modules/log-retention) — ops-workflows(다른 저장소라 모듈 경로를 못 씀) · 35-web 이 읽는다"
  value       = module.retention.days
}
