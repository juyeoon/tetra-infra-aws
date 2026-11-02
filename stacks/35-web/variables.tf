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

variable "services" {
  description = <<-EOT
    Portal · Console (화면 + API 한 이미지, 플랜 4-6절). 키 = 서비스 이름 = 서브넷 tier = ECR 저장소 이름.
    domain/zone      : ACM 인증서 이름과 DNS 검증 레코드를 넣을 Route53 퍼블릭 영역
    public           : true = 인터넷 ALB(public 서브넷) + 별칭 레코드 + WAF / false = internal ALB, 공개 레코드 없음
    db_secrets       : 태스크 정의 secrets 로 넣을 금고 (20-platform db_secret_arns 의 키) — <접두사>_USERNAME · _PASSWORD 로 들어간다
    app_secrets      : 앱 비밀값 — 환경변수 이름 → "<app_secrets 또는 external_app_secrets 키>:<JSON 키>" (값은 사람이 넣는다)
    health_check_path: 임시 이미지 동안 "/", 앱이 나오면 "/actuator/health/liveness" (DB 를 보지 않는 경로 — 런북 8-0 · 8-5-7)
  EOT
  type = map(object({
    domain            = string
    zone              = string
    public            = bool
    cpu               = number
    memory            = number
    desired_count     = number
    health_check_path = string
    db_secrets        = map(string) # 환경변수 접두사 → 금고 키
    app_secrets       = map(string) # 환경변수 → "<금고 키>:<JSON 키>"
    environment       = map(string) # 서비스별 일반 환경변수 (비밀값 아님) — 앱의 application.yml 과 이름을 맞춘다
  }))
}

variable "container_port" {
  description = "Spring Boot 기본 포트 — ALB 대상 그룹 · 태스크 SG"
  type        = number
}

variable "bootstrap_image" {
  description = "11단계 앱 이미지 전까지 서비스를 띄울 임시 이미지 (8080 에서 응답). 이후 CI 가 태스크 정의를 바꾼다"
  type        = string
}

variable "db_name" {
  description = "앱이 쓰는 스키마 (5단계 — 공용 스키마 tetra_platform)"
  type        = string
}

variable "log_retention_days" {
  type = number
}

variable "health_check_grace_seconds" {
  description = "태스크 시작 뒤 ALB 헬스체크 실패를 무시하는 시간 — Spring Boot 기동 시간보다 길게"
  type        = number
}

variable "waf_rate_limit" {
  description = "IP 하나가 5분 동안 보낼 수 있는 요청 수 (처음엔 Count 모드로 관찰)"
  type        = number
}

variable "waf_rate_limit_block" {
  description = "false = Count(기록만), true = Block"
  type        = bool
}

variable "tenant_bucket_prefixes" {
  description = "워크플로우(WF5)가 테넌트마다 만드는 버킷 이름 접두사 — 태스크 역할 권한 범위"
  type = object({
    storage = string
    audit   = string
  })
}

variable "ses_from_domain" {
  type = string
}

variable "state_machine_prefix" {
  description = "Console 이 시작할 Step Functions 이름 접두사 (JYP ops-workflows)"
  type        = string
}

variable "sqs_queue_prefix" {
  description = "Console 이 수신할 결과 큐 이름 접두사 (JYP ops-workflows)"
  type        = string
}

variable "app_secrets" {
  description = "앱 비밀값 금고 — 키 → Secrets Manager 이름. Terraform 은 빈 금고만 만들고 값은 런북 절차로 넣는다(state 에 비밀값을 남기지 않음)"
  type        = map(string)
}

variable "external_app_secrets" {
  description = "Terraform 밖에서 사람이 만든 앱 비밀값 금고 — 키 → Secrets Manager 이름. 이름으로 ARN 만 조회한다(secrets.tf)"
  type        = map(string)

  validation {
    condition     = length(setintersection(keys(var.external_app_secrets), keys(var.app_secrets))) == 0
    error_message = "external_app_secrets 키는 app_secrets 키와 겹치면 안 됩니다."
  }
}

variable "prometheus_url" {
  description = "36-monitoring 이 만드는 사설 이름 — 고정 이름이라 35-web 은 36 을 읽지 않는다 (2026-10-26)"
  type        = string
}

variable "issuance_alb_name" {
  description = "발급 ALB 이름 — LBC(ingress-keeper)가 만든다. 조회하지 않고 이름만 Console(OPS-05)에 넘긴다"
  type        = string
}

variable "monitoring_dlq_names" {
  description = "Console(OPS-05)이 메시지 수를 볼 자동화 DLQ 이름 — 큐는 JYP ops-workflows 가 만든다(이 저장소 밖이라 참조 대신 이름)"
  type        = list(string)
}
