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
    health_check_path = "/actuator/health/liveness" # 앱 프로세스만 본다 — /actuator/health 는 DB 를 포함해 RDS 를 끄면 503 → 태스크 교체 반복 (런북 8-5-7)
    db_secrets        = { DB = "admin" }            # → DB_USERNAME · DB_PASSWORD (+ 공통 DB_URL)
    # portal 저장소 api/src/main/resources/application.yml 기준 (Portal 계획서 3절 · P5)
    app_secrets = {
      PORTAL_JWT_SECRET         = "portal:jwtSecret"
      PASSWORD_LINK_HMAC_SECRET = "password-link:hmacSecret" # Console 이 서명한 가입 메일 링크를 검증 — Console 과 같은 값
    }
    environment = {
      MAIL_FROM         = "Tetra <no-reply@tetraops.cloud>"
      MAIL_SUPPORT_TO   = "tetra.ops.1@gmail.com" # 문의 메일 받는 주소 (2026-10-19 결정 · 같은 날 주소 정정) — SES 샌드박스라 인증 필요(런북)
      EVENT_ROOT_DOMAIN = "tetraops.cloud"        # 이벤트 주소 {slug}.{tenant_id}.<이 값> (상세 · 모니터링 도메인 · 사전 가이드 세션 주소). 테넌트 root_domain(고객사 도메인)은 쓰지 않음
    }
  }
  console = {
    domain            = "console.gamza-dev.shop" # JYP 도메인 (2026-10-17) — 공개 레코드 없음, 운영자는 hosts
    zone              = "gamza-dev.shop"
    public            = false
    cpu               = 512
    memory            = 1024
    desired_count     = 1
    health_check_path = "/actuator/health/liveness"             # Portal 과 같은 이유 — readiness 는 db 를 포함해 RDS 를 끄면 503 → 태스크 교체 반복 (런북 8-5-7)
    db_secrets        = { DB = "admin", MIGRATOR = "migrator" } # MIGRATOR_* = WF5 테넌트 스키마 Flyway (앱 코드에는 아직 없음)
    # console 저장소 api/src/main/resources/application.yml (feat/console-api-mvp, 2026-10-16) 기준
    # SFN_*_STATE_MACHINE_ARN: ops-workflows 상태 머신 (2026-10-21 추가)
    # SLACK_*: 운영자 알림 Slack(chat.postMessage) — 앱 코드는 이 설정 뒤에 나온다 (2026-11-02)
    app_secrets = {
      OPS_JWT_SECRET            = "console:jwtSecret"
      PASSWORD_LINK_HMAC_SECRET = "password-link:hmacSecret" # 가입 메일 링크 서명 — Portal 과 같은 값
      SLACK_BOT_TOKEN           = "slack-ops-bot:token"      # 봇 토큰 — 금고는 밖에서 만듦(external_app_secrets)
    }
    environment = {
      MAIL_FROM                     = "Tetra Operation <no-reply@tetraops.cloud>"
      PORTAL_BASE_URL               = "https://portal.daran.cloud"
      SFN_APPROVE_STATE_MACHINE_ARN = "arn:aws:states:ap-northeast-2:261806339876:stateMachine:tetra-dev-event-register"
      SFN_TENANT_STATE_MACHINE_ARN  = "arn:aws:states:ap-northeast-2:261806339876:stateMachine:tetra-dev-tenant-provision"
      SQS_APPROVE_RESULT_QUEUE      = "tetra-dev-approve-result" # WF1-2 승인 결과 — 큐 이름(URL 아님), JYP 확정 2026-10-19
      SQS_TENANT_RESULT_QUEUE       = "tetra-dev-tenant-result"  # WF5 테넌트 등록 결과
      # WF2-1 · WF2-2 · WF4 공용 — Console 리스너는 아직 없음(미리 넣음). 큐는 SSE-SQS 라 KMS 권한 불필요
      SQS_EVENT_LIFECYCLE_RESULT_QUEUE = "tetra-dev-event-lifecycle-result"
      # Slack 메시지 · 리포트 메일의 콘솔 링크 — 운영자가 SSM 포트 포워딩으로 여는 주소(outputs.tf urls). tetra.console.base-url
      CONSOLE_BASE_URL      = "https://console.gamza-dev.shop:8444"
      SLACK_NOTIFY_ENABLED  = "true"
      SLACK_CHANNEL_URGENT  = "C0CDXT01RDL"
      SLACK_CHANNEL_WARNING = "C0CE1P0459P"
      SLACK_CHANNEL_INFO    = "C0CEU7NSHT2"
    }
  }
}

# 앱 비밀값 금고 (2026-10-19) — 빈 금고만 Terraform, 값은 런북 8-5(get-random-password → put-secret-value)
app_secrets = {
  portal        = "tetra/dev/portal/app"           # {"jwtSecret": "…"} 32바이트 이상
  console       = "tetra/dev/console/app"          # {"jwtSecret": "…"} 32바이트 이상, portal 과 다른 값
  password-link = "tetra/dev/shared/password-link" # {"hmacSecret": "…"} Console 서명 · Portal 검증 공용
}

# Terraform 밖에서 사람이 만든 금고 (2026-11-02) — 이름으로 ARN 만 조회, 기본 키(aws/secretsmanager) 암호화
external_app_secrets = {
  slack-ops-bot = "tetra/dev/slack/ops-bot" # {"token": "xoxb-…"} Console 운영자 알림 봇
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

prometheus_url = "http://prometheus.tetra.internal:9090" # 36-monitoring 내부 NLB (2026-10-26)

issuance_alb_name = "tetra-dev-issuance-alb" # infra-k8s platform/ingress-keeper — 40-edge 와 같은 값

# 자동화 DLQ (JYP ops-workflows) — 결과 큐 3개의 DLQ + 스케줄러 · 워크플로우 이벤트 DLQ
monitoring_dlq_names = [
  "tetra-dev-approve-result-dlq",
  "tetra-dev-event-lifecycle-result-dlq",
  "tetra-dev-tenant-result-dlq",
  "tetra-dev-scheduler-dlq",
  "tetra-dev-wf-events-dlq",
]
