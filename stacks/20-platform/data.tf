# 앞 스택 output 을 읽기만 한다 (플랜 3-4절: 의존은 한 방향)
data "terraform_remote_state" "network" {
  backend = "s3"
  config = {
    bucket = var.state_bucket
    key    = "tetra/${var.env}/network.tfstate"
    region = var.region
  }
}

data "terraform_remote_state" "gitlab" {
  backend = "s3"
  config = {
    bucket = var.state_bucket
    key    = "tetra/${var.env}/gitlab.tfstate"
    region = var.region
  }
}

# 로그 보관 기간 한 표 (출력만 있는 로컬 모듈 — state 의존 없음)
module "retention" {
  source = "../../modules/log-retention"
}

# 발급 서비스 도메인의 퍼블릭 영역 — 수동으로 만든 것이라 조회만 (state 에 넣지 않음)
data "aws_route53_zone" "issuance" {
  name         = var.issuance_domain
  private_zone = false
}

locals {
  name = "tetra-${var.env}"
  net  = data.terraform_remote_state.network.outputs

  db_subnet_ids = local.net.subnet_ids_by_tier["db"]
  relay_sg_id   = data.terraform_remote_state.gitlab.outputs.security_group_ids["ssm-relay"]
  runner_sg_id  = data.terraform_remote_state.gitlab.outputs.security_group_ids["runner"]
}
