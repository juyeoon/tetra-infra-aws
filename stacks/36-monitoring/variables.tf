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
  description = "앞 스택(network · eks · web) state 를 읽을 버킷"
  type        = string
}

variable "prometheus_port" {
  description = "Prometheus 포트 — monitoring/kube-prometheus-stack-prometheus Service 와 같게 (NLB 리스너 · 대상 그룹 · SG, 2026-10-26)"
  type        = number
}

variable "internal_zone_name" {
  description = "VPC 안에서만 쓰는 사설 영역 — 내부 서비스 이름용. gitlab.tetra 영역(15-gitlab)과 별개 (2026-10-26)"
  type        = string
}

variable "prometheus_record_name" {
  description = "Prometheus NLB 레코드 이름 — <이름>.<internal_zone_name>. 35-web prometheus_url 과 맞춘다 (2026-10-26)"
  type        = string
}

variable "nlb_subnet_tier" {
  description = "NLB 를 둘 서브넷 용도 — 내부 LB 관례(kubernetes.io/role/internal-elb 태그가 붙은 app tier, 10-network) (2026-10-26)"
  type        = string
}
