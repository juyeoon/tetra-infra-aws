# 앞 스택 output 을 읽기만 한다 (플랜 3-4절: 의존은 한 방향). 30-eks 와는 서로 모른다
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

data "terraform_remote_state" "platform" {
  backend = "s3"
  config = {
    bucket = var.state_bucket
    key    = "tetra/${var.env}/platform.tfstate"
    region = var.region
  }
}

# 로그 보관 기간 한 표 (출력만 있는 로컬 모듈 — state 의존 없음)
module "retention" {
  source = "../../modules/log-retention"
}

# 도메인 영역은 수동으로 만든 것 — 조회만 (state 에 넣지 않는다)
data "aws_route53_zone" "this" {
  for_each     = toset([for s in values(var.services) : s.zone])
  name         = each.key
  private_zone = false
}

locals {
  name = "tetra-${var.env}"
  net  = data.terraform_remote_state.network.outputs
  pf   = data.terraform_remote_state.platform.outputs

  vpc_id            = local.net.vpc_id
  public_subnet_ids = local.net.subnet_ids_by_tier["public"]
  relay_sg_id       = data.terraform_remote_state.gitlab.outputs.security_group_ids["ssm-relay"]
  rds_sg_id         = local.pf.rds_security_group_id

  # 공개 서비스는 public 서브넷에 ALB, 아니면 자기 서브넷(internal). 태스크는 항상 자기 서브넷
  alb_subnet_ids = { for k, s in var.services : k => s.public ? local.public_subnet_ids : local.net.subnet_ids_by_tier[k] }

  jdbc_url = "jdbc:mysql://${local.pf.rds_address}:${local.pf.rds_port}/${var.db_name}"

  # rds_address = <식별자>.<임의>.<리전>.rds.amazonaws.com — 20-platform 에 output 을 늘리지 않고 앞부분만 쓴다
  rds_identifier = split(".", local.pf.rds_address)[0]
}
