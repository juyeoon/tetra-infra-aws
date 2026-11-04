# 로그 보관 기간 한 표 (출력만 있는 로컬 모듈 — state 의존 없음)
module "retention" {
  source = "../../modules/log-retention"
}
