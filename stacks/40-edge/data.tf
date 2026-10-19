# 앞 스택 output 을 읽기만 한다 (플랜 3-4절: 의존은 한 방향)
data "terraform_remote_state" "network" {
  backend = "s3"
  config = {
    bucket = var.state_bucket
    key    = "tetra/${var.env}/network.tfstate"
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

data "terraform_remote_state" "eks" {
  backend = "s3"
  config = {
    bucket = var.state_bucket
    key    = "tetra/${var.env}/eks.tfstate"
    region = var.region
  }
}

# 발급 ALB 는 Terraform 이 아니라 LBC(ingress-keeper)가 만든다 — 이름으로 조회
data "aws_lb" "issuance" {
  name = var.issuance_alb_name
}

data "aws_cloudfront_connection_group" "default" {
  id = var.connection_group_id
}

# 관리형 정책 (이름으로 조회)
data "aws_cloudfront_cache_policy" "disabled" {
  name = "Managed-CachingDisabled"
}

data "aws_cloudfront_origin_request_policy" "all_except_host" {
  name = "Managed-AllViewerExceptHostHeader"
}

locals {
  name        = "tetra-${var.env}"
  vpc_id      = data.terraform_remote_state.network.outputs.vpc_id
  logs_bucket = data.terraform_remote_state.platform.outputs.logs_bucket
  alb_sg_id   = data.terraform_remote_state.eks.outputs.issuance_alb_security_group_id
}
