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

locals {
  name = "tetra-${var.env}"
  net  = data.terraform_remote_state.network.outputs
  gl   = data.terraform_remote_state.gitlab.outputs

  cluster_name   = local.net.cluster_name # 서브넷 태그(kubernetes.io/cluster/…, karpenter.sh/discovery)와 같은 값
  vpc_id         = local.net.vpc_id
  app_subnet_ids = local.net.subnet_ids_by_tier["app"]

  relay_sg_id  = local.gl.security_group_ids["ssm-relay"]
  gitlab_sg_id = local.gl.security_group_ids["gitlab-ec2"]
  rds_sg_id    = data.terraform_remote_state.platform.outputs.rds_security_group_id

  loki_bucket_arn = data.terraform_remote_state.platform.outputs.loki_bucket.arn # Pod Identity loki 권한 대상 (pod_identity.tf)

  cluster_sg_id = aws_eks_cluster.this.vpc_config[0].cluster_security_group_id
}
