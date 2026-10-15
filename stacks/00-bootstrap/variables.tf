variable "region" {
  description = "state 버킷을 만들 리전"
  type        = string
  default     = "ap-northeast-2"
}

variable "account_id" {
  description = "apply 를 허용할 AWS 계정 ID (버킷 이름에도 들어감)"
  type        = string
  default     = "261806339876"
}

variable "env" {
  description = "환경 이름 — 인프라는 한 벌만 둔다 (D1)"
  type        = string
  default     = "dev"
}

variable "owner" {
  description = "Owner 태그 — 인프라 생성 담당"
  type        = string
  default     = "drs"
}

variable "noncurrent_version_days" {
  description = "덮어쓰인 이전 state 판을 보관하는 일수"
  type        = number
  default     = 90
}
