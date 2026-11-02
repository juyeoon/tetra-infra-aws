variable "region" {
  type = string
}

variable "account_id" {
  type = string
}

variable "env" {
  type = string
}

variable "owner" {
  type = string
}

variable "state_bucket" {
  description = "앞 스택(network · gitlab) state 를 읽을 버킷"
  type        = string
}

variable "issuance_domain" {
  description = "발급 서비스 도메인 — SES 발신 도메인으로도 쓴다 (Route53 영역은 수동, 조회만)"
  type        = string
}

variable "ecr_repositories" {
  description = "ECR 저장소 이름 (tetra/ 아래) — 이미지 3 · 외부 이미지 미러 1 · Helm 차트(OCI) 2"
  type        = list(string)
}

variable "rds" {
  description = "RDS MySQL 설정 (플랜 3-2 데이터 행, D5)"
  type = object({
    engine_version        = string
    instance_class        = string
    allocated_storage     = number
    max_allocated_storage = number
    multi_az              = bool
    db_name               = string
    master_username       = string
    backup_retention_days = number
    backup_window         = string # UTC
    maintenance_window    = string # UTC
  })
}

variable "db_secret_names" {
  description = "DB 계정별 비밀값 빈 칸 (값은 5단계에서 손으로 넣는다)"
  type        = map(string)
}

variable "alarm_emails" {
  description = "경보 메일 구독 — apply 후 각 주소에서 Confirm 해야 받는다"
  type        = list(string)
}

variable "chatbot_slack" {
  description = "Slack 경보(chatbot.tf) — 워크스페이스 ID(T…, 콘솔에서 연결) · 심각도별 채널 ID(C…, 키 critical · warning). 비밀 아님"
  type = object({
    team_id  = string
    channels = map(string)
  })
}

variable "log_expire_days" {
  type = number
}
