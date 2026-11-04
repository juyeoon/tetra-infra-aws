# 40-edge 값 (env = dev, 런북 9단계). 비밀값 없음 — Git 에 커밋한다
region       = "ap-northeast-2"
account_id   = "261806339876"
env          = "dev"
owner        = "drs"
state_bucket = "tetra-tfstate-261806339876"

issuance_alb_name   = "tetra-dev-issuance-alb"
connection_group_id = "cg_3KHlGbjrsUa4qonD6ymLpuQuNbM" # 기본 connection group (2026-10-05 CloudFront 가 생성, IsDefault=true)

copy_template_role_name = "tetra-dev-wf-copy-template" # JYP 확정 2026-10-19

waf_rate_limit = 3000  # IP 당 5분 — Count 로 시작, 시험 · 부하 테스트 뒤 조정
waf_block      = false # 처음엔 기록만 (플랜 4-7 도입 순서)
waf_attach     = false # 2026-11-04 MVP 부하 테스트 동안 뗀다 — 끝나면 true 로 되돌리는 MR (ACL·규칙은 그대로 남아 있음)

log_prefix = "cloudfront"
