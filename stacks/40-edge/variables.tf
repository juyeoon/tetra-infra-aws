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
  description = "앞 스택 state 를 읽을 버킷"
  type        = string
}

variable "issuance_alb_name" {
  description = "발급 ALB 이름 — 7단계 ingress-keeper 가 LBC 로 만든 것을 이름으로 조회(VPC Origin 대상)"
  type        = string
}

variable "connection_group_id" {
  description = "CloudFront 기본(공유) connection group — 계정에 하나, CloudFront 가 자동으로 만든 것. 테넌트 와일드카드 레코드가 이 라우팅 엔드포인트를 가리킨다"
  type        = string
}

variable "copy_template_role_name" {
  description = "템플릿 버킷 apps/* 를 읽는 승인 흐름 역할(JYP ops-workflows) — 아직 없어도 된다(조건으로만 씀)"
  type        = string
}

variable "waf_rate_limit" {
  description = "IP 당 5분 요청 한도 — 세션 · 번호표 · claim 경로만. 통신사 · 회사망 NAT 를 고려해 넉넉하게(플랜 4-7)"
  type        = number
}

variable "waf_attach" {
  description = "false = 웹 ACL 을 배포에서 뗀다(ACL 자체는 남김 — true 로 바꾸면 그대로 다시 붙는다). 부하 테스트 동안만 false"
  type        = bool
  default     = true
}

variable "waf_block" {
  description = "false = 모든 WAF 규칙 Count(기록만). 실제 트래픽을 본 뒤 true 로"
  type        = bool
}

variable "log_prefix" {
  description = "CloudFront 접근 로그 — 20-platform 로그 버킷 안의 접두사"
  type        = string
}
