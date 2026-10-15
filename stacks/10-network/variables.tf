variable "region" {
  type = string
}

variable "account_id" {
  description = "apply 를 허용할 AWS 계정 ID"
  type        = string
}

variable "env" {
  type = string
}

variable "owner" {
  description = "Owner 태그"
  type        = string
}

variable "cluster_name" {
  description = "EKS 클러스터 이름 — app 서브넷 태그 kubernetes.io/cluster/<이름> 에 들어간다 (20-platform 과 같은 값)"
  type        = string
}

variable "vpc_cidr" {
  type = string
}

variable "azs" {
  description = "AZ 별칭 → 실제 AZ 이름"
  type        = map(string)
}

variable "subnets" {
  description = "서브넷 이름(<용도>-<az 별칭>) → CIDR · AZ 별칭 · 용도(tier)"
  type = map(object({
    cidr = string
    az   = string
    tier = string # public | app | portal | console | tools | db
  }))

  validation {
    condition     = alltrue([for s in values(var.subnets) : contains(["public", "app", "portal", "console", "tools", "db"], s.tier)])
    error_message = "tier 는 public · app · portal · console · tools · db 중 하나여야 합니다."
  }
}

variable "interface_endpoints" {
  description = "Interface VPC 엔드포인트로 만들 서비스 이름 (com.amazonaws.<region>. 뒤 부분)"
  type        = list(string)
}

variable "flow_log_retention_days" {
  type = number
}
