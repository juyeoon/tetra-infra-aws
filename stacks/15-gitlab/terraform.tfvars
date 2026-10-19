# 15-gitlab 값 (env = dev, 플랜 5-5절 · 런북 3단계). 비밀값 없음 — Git 에 커밋한다
region       = "ap-northeast-2"
account_id   = "261806339876"
env          = "dev"
owner        = "drs"
gitlab_fqdn  = "gitlab.tetra" # 내부 전용 이름 (2026-10-15) — 브라우저에서는 http://gitlab.tetra 로 입력
state_bucket = "tetra-tfstate-261806339876"

# EC2 5대 — 모두 tools-a (2026-10-15 결정, runner-build 2026-10-19 추가)
instances = {
  gitlab           = { type = "m7i.xlarge", disk_gb = 100, arch = "x86_64" }    # 4 vCPU / 16GB — GitLab 권장 최소 4 vCPU / 8GB
  runner-general   = { type = "t3.large", disk_gb = 50, arch = "x86_64" }       # 2 vCPU / 8GB — 빌드(Gradle·npm·이미지), 이미지가 amd64 라 x86
  runner-protected = { type = "t3.medium", disk_gb = 30, arch = "x86_64" }      # 2 vCPU / 4GB — apply·배포만
  runner-build     = { type = "m7i-flex.large", disk_gb = 60, arch = "x86_64" } # 2 vCPU / 8GB — 앱 이미지 빌드·Testcontainers (privileged, DinD), 동시 작업 1. 비버스트형(긴 빌드에도 크레딧 없음)
  ssm-relay        = { type = "t4g.nano", disk_gb = 8, arch = "arm64" }         # 2 vCPU / 0.5GB — 포트 포워딩 중계만
}

snapshot_retain_count          = 7
backup_expire_days             = 14
ssm_session_log_retention_days = 90
