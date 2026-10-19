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

variable "gitlab_fqdn" {
  description = "GitLab 주소 — VPC 사설 영역과 각자 PC 의 hosts 에서만 쓰는 내부 이름 (공개 도메인 tetraops.cloud 는 발급 서비스 전용)"
  type        = string
}

variable "state_bucket" {
  description = "10-network state 를 읽을 버킷"
  type        = string
}

variable "instances" {
  description = "EC2 5대의 타입·디스크(GB)·아키텍처"
  type = map(object({
    type    = string
    disk_gb = number
    arch    = string # x86_64 | arm64
  }))
}

variable "snapshot_retain_count" {
  description = "GitLab 디스크 일일 스냅샷 보관 개수(일)"
  type        = number
}

variable "backup_expire_days" {
  description = "S3 의 gitlab-backup 파일 보관 일수"
  type        = number
}

variable "ssm_session_log_retention_days" {
  type = number
}
