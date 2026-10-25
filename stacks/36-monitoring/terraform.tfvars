# 36-monitoring 값 (env = dev, 2026-10-26). 비밀값 없음 — Git 에 커밋한다
region       = "ap-northeast-2"
account_id   = "261806339876"
env          = "dev"
owner        = "drs"
state_bucket = "tetra-tfstate-261806339876"

prometheus_port        = 9090
internal_zone_name     = "tetra.internal"
prometheus_record_name = "prometheus" # → prometheus.tetra.internal (35-web prometheus_url)
nlb_subnet_tier        = "app"
