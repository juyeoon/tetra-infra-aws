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
  description = "앞 스택(network · gitlab · platform) state 를 읽을 버킷"
  type        = string
}

variable "cluster_version" {
  description = "EKS 쿠버네티스 버전 (플랜 3-0 — 1.36, 2026-10-15 결정)"
  type        = string
}

variable "cluster_log_types" {
  type = list(string)
}

variable "cluster_log_retention_days" {
  type = number
}

variable "admin_principal_arns" {
  description = "클러스터 관리자 Access entry — IAM 사용자 · 역할 ARN (그룹 불가). 런북 6-0 (2026-10-17 확정)"
  type        = list(string)
}

variable "node_groups" {
  description = "관리형 노드 그룹 (app 노드는 Karpenter — 7단계). desired 는 처음 값만, 이후 Terraform 이 되돌리지 않는다"
  type = map(object({
    instance_types = list(string)
    min_size       = number
    desired_size   = number
    max_size       = number
    disk_gb        = number
    labels         = map(string)
    taints = list(object({
      key    = string
      value  = string
      effect = string # NO_SCHEDULE | NO_EXECUTE | PREFER_NO_SCHEDULE
    }))
  }))
}

variable "addon_versions" {
  description = "EKS 애드온 버전 고정 (1.36 기본 버전, 2026-10-17 조회)"
  type        = map(string)
}

variable "app_port" {
  description = "발급 API 컨테이너 포트 — 발급 ALB 가 Pod IP 로 직접 보낸다(target-type ip)"
  type        = number
}

variable "app_management_port" {
  description = "발급 API 관리 포트(Actuator: 헬스체크 · 지표) — 요청 처리 스레드와 분리 (2026-10-17 B-2). ALB 헬스체크가 Pod 로 직접 온다"
  type        = number
}

variable "eso_secret_prefixes" {
  description = "External Secrets 가 읽을 수 있는 Secrets Manager 이름 접두사"
  type        = list(string)
}

variable "cluster_secrets" {
  description = "클러스터 안 앱의 비밀값 금고 — 키 → Secrets Manager 이름. Terraform 은 빈 금고만 만들고 값은 사람이 넣는다(state 에 비밀값을 남기지 않음). External Secrets 가 읽으므로 eso_secret_prefixes 안의 이름이어야 한다"
  type        = map(string)
}
