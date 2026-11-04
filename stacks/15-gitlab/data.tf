# 10-network 의 출력값 (VPC · 서브넷 ID)
data "terraform_remote_state" "network" {
  backend = "s3"
  config = {
    bucket = var.state_bucket
    key    = "tetra/${var.env}/network.tfstate"
    region = var.region
  }
}

# Amazon Linux 2023 최신 AMI (AWS 공개 파라미터). AMI 가 바뀌어도 인스턴스를 다시 만들지 않게 ec2.tf 에서 ignore_changes
data "aws_ssm_parameter" "al2023" {
  for_each = toset(["x86_64", "arm64"])
  name     = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-${each.key}"
}

# 로그 보관 기간 한 표 (출력만 있는 로컬 모듈 — state 의존 없음)
module "retention" {
  source = "../../modules/log-retention"
}

locals {
  name    = "tetra-${var.env}"
  net     = data.terraform_remote_state.network.outputs
  vpc_id  = local.net.vpc_id
  tools_a = local.net.subnet_ids["tools-a"]
  tools_c = local.net.subnet_ids["tools-c"]

  gitlab_fqdn = var.gitlab_fqdn
}
