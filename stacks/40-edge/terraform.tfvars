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
waf_attach     = true  # 11-04 부하 테스트는 WAF 를 붙인 채로(전 규칙 Count). 떼기는 프로바이더 문제로 실패 — distribution.tf 주석 참고

log_prefix = "cloudfront"
