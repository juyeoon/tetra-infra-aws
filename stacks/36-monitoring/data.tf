# 앞 스택 output 을 읽기만 한다 (플랜 3-4절: 의존은 한 방향)
# network·eks·web 을 모두 읽는 소비자 — 35-web·30-eks 는 서로 모른다는 원칙을 지키려고 따로 둔다(2026-10-26)
data "terraform_remote_state" "network" {
  backend = "s3"
  config = {
    bucket = var.state_bucket
    key    = "tetra/${var.env}/network.tfstate"
    region = var.region
  }
}

data "terraform_remote_state" "eks" {
  backend = "s3"
  config = {
    bucket = var.state_bucket
    key    = "tetra/${var.env}/eks.tfstate"
    region = var.region
  }
}

data "terraform_remote_state" "web" {
  backend = "s3"
  config = {
    bucket = var.state_bucket
    key    = "tetra/${var.env}/web.tfstate"
    region = var.region
  }
}

locals {
  name = "tetra-${var.env}"
  net  = data.terraform_remote_state.network.outputs

  vpc_id         = local.net.vpc_id
  nlb_subnet_ids = local.net.subnet_ids_by_tier[var.nlb_subnet_tier]
  node_sg_id     = data.terraform_remote_state.eks.outputs.node_security_group_id
  task_sg_ids    = data.terraform_remote_state.web.outputs.task_security_group_ids # portal · console
}
