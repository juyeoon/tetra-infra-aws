# 20-platform 값 (env = dev, 플랜 3-4절 · 런북 4단계). 비밀값 없음 — Git 에 커밋한다
region          = "ap-northeast-2"
account_id      = "261806339876"
env             = "dev"
owner           = "drs"
state_bucket    = "tetra-tfstate-261806339876"
issuance_domain = "tetraops.cloud"

ecr_repositories = [
  "issuance-api",
  "portal",
  "console",
  "mirror/redis-exporter", # 이벤트 Redis 사이드카 — Docker Hub 이미지를 사람이 복사(pull/tag/push)
  "charts/tenant",
  "charts/event",
]

# PoC 와 같은 크기(db.m7g.large · gp3 50GB) + Multi-AZ · 자동 확장 상한 (2026-10-16)
rds = {
  engine_version        = "8.4"
  instance_class        = "db.m7g.large"
  allocated_storage     = 50
  max_allocated_storage = 200
  multi_az              = true
  db_name               = "tetra"
  master_username       = "tetra_admin"
  backup_retention_days = 7
  backup_window         = "18:00-19:00"         # UTC = 한국 03:00-04:00
  maintenance_window    = "sun:19:00-sun:20:00" # UTC = 한국 월 04:00-05:00
}

db_secret_names = {
  app      = "tetra/dev/db/app"      # 발급 API · tetra_app
  admin    = "tetra/dev/db/admin"    # Portal · Console
  migrator = "tetra/dev/db/migrator" # 스키마 변경
}

alarm_emails = [
  "daranshin25@gmail.com",
  "yonaonair@gmail.com",
  "18cwceark@gmail.com"
]

# Slack 경보 (AWS Chatbot, 2026-11-02) — 인프라 전용 채널. 서비스 채널(35-web SLACK_CHANNEL_URGENT · _WARNING, Console 운영자 알림)과 보는 팀이 달라 따로 둔다
chatbot_slack = {
  team_id = "T0C0BNASZEC" # sesac-inno-final — 콘솔에서 연결(사람)
  channels = {
    critical = "C0CDYFEJ3L5" # urgent
    warning  = "C0CDXHE2MDZ" # warning
  }
}

log_expire_days = 90
