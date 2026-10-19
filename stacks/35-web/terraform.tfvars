# 35-web 값 (env = dev, 플랜 4-6 · 4-6-2절 · 런북 8-0). 비밀값 없음 — Git 에 커밋한다
region       = "ap-northeast-2"
account_id   = "261806339876"
env          = "dev"
owner        = "drs"
state_bucket = "tetra-tfstate-261806339876"

# 태스크 0.5 vCPU / 1GB × 1 (dev 한 벌) — 시연 전 2 로 (AZ a · c)
services = {
  portal = {
    domain            = "portal.daran.cloud" # drs 도메인
    zone              = "daran.cloud"
    public            = true
    cpu               = 512
    memory            = 1024
    desired_count     = 1
    health_check_path = "/"              # 앱 배포 후 "/actuator/health"
    db_secrets        = { DB = "admin" } # → DB_USERNAME · DB_PASSWORD (+ 공통 DB_URL)
    environment       = {}               # Portal API 는 아직 없음 — application.yml 이 생기면 맞춘다
  }
  console = {
    domain            = "console.gamza-dev.shop" # JYP 도메인 (2026-10-17) — 공개 레코드 없음, 운영자는 hosts
    zone              = "gamza-dev.shop"
    public            = false
    cpu               = 512
    memory            = 1024
    desired_count     = 1
    health_check_path = "/"
    db_secrets        = { DB = "admin", MIGRATOR = "migrator" } # MIGRATOR_* = WF5 테넌트 스키마 Flyway (앱 코드에는 아직 없음)
    # console 저장소 api/src/main/resources/application.yml (feat/console-api-mvp, 2026-10-16) 기준
    # 아직 못 넣은 것: SFN_*_STATE_MACHINE_ARN (JYP ops-workflows 이후), OPS_JWT_SECRET · PASSWORD_LINK_HMAC_SECRET (비밀값 — 금고 방식 결정 후)
    environment = {
      MAIL_FROM                = "Tetra Operation <no-reply@tetraops.cloud>"
      PORTAL_BASE_URL          = "https://portal.daran.cloud"
      SQS_APPROVE_RESULT_QUEUE = "tetra-dev-approve-result" # WF1-2 승인 결과 — 큐 이름(URL 아님), JYP 확정 2026-10-19
      SQS_TENANT_RESULT_QUEUE  = "tetra-dev-tenant-result"  # WF5 테넌트 등록 결과
      # WF2-1 · WF2-2 · WF4 공용 — Console 리스너는 아직 없음(미리 넣음). 큐는 SSE-SQS 라 KMS 권한 불필요
      SQS_EVENT_LIFECYCLE_RESULT_QUEUE = "tetra-dev-event-lifecycle-result"
    }
  }
}

container_port             = 8080
bootstrap_image            = "public.ecr.aws/nginx/nginx-unprivileged:1.31.7-alpine"
db_name                    = "tetra_platform"
log_retention_days         = 30
health_check_grace_seconds = 120

waf_rate_limit       = 2000
waf_rate_limit_block = false

tenant_bucket_prefixes = {
  storage = "tetra-storage-dev-"    # 테넌트 콘텐츠 (배너 assets/banners/{event_id}/)
  audit   = "tetra-audit-logs-dev-" # 발급 이력 CSV · 리포트 (D22)
}

ses_from_domain      = "tetraops.cloud"
state_machine_prefix = "tetra-dev-"
sqs_queue_prefix     = "tetra-dev-" # 결과 큐 3개 + DLQ — 수신 권한은 접두사로 (DLQ 도 포함됨)
