# EKS 클러스터 tetra-dev — API private only, Access entry(API) 인증 (플랜 3-2 · 10절)

resource "aws_cloudwatch_log_group" "cluster" {
  name              = "/aws/eks/${local.cluster_name}/cluster" # EKS 가 쓰는 고정 이름
  retention_in_days = module.retention.days.eks_control        # 365 — ISMS-P 2.9.4 (modules/log-retention)
}

resource "aws_eks_cluster" "this" {
  name     = local.cluster_name
  version  = var.cluster_version
  role_arn = aws_iam_role.cluster.arn

  vpc_config {
    subnet_ids              = local.app_subnet_ids
    endpoint_private_access = true
    endpoint_public_access  = false # 사람은 SSM 중계 포트 포워딩(10-1절)
  }

  access_config {
    authentication_mode = "API" # aws-auth ConfigMap 안 씀
    # 만든 주체(CI 보호 Runner 역할)에게 자동으로 관리자를 주지 않는다 — 관리자는 access.tf 목록만
    bootstrap_cluster_creator_admin_permissions = false
  }

  # vpc-cni · kube-proxy · coredns 를 EKS 기본(자체 관리)으로 깔지 않고 addons.tf 의 관리형 애드온으로만
  bootstrap_self_managed_addons = false

  enabled_cluster_log_types = var.cluster_log_types

  upgrade_policy {
    support_type = "STANDARD" # 표준 지원이 끝나도 확장 지원(추가 요금)으로 넘어가지 않게
  }

  depends_on = [
    aws_iam_role_policy_attachment.cluster,
    aws_cloudwatch_log_group.cluster,
  ]
}
