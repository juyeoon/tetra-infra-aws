# 관리형 노드 그룹 2개 — system(운영 도구 · Karpenter · ArgoCD) · redis(이벤트마다 1대).
# app 노드는 Karpenter NodePool(7단계). 플랜 4-1 · 4-2절, D6 · D15.
#
# redis 는 오토스케일러가 없다 — 워크플로우(JYP)가 desired 를 +1 하고, 끝나면 그 이벤트의 인스턴스만 지정해 종료한다.
# 그래서 두 그룹 모두 desired_size 는 처음 값만 쓰고 이후 Terraform 이 되돌리지 않는다(ignore_changes).

resource "aws_launch_template" "node" {
  for_each = var.node_groups

  name = "${local.name}-eks-${each.key}"

  # 시작 템플릿에 SG 를 적으면 EKS 가 클러스터 SG 를 자동으로 붙이지 않는다 → 둘 다 적는다
  vpc_security_group_ids = [local.cluster_sg_id, aws_security_group.node.id]

  metadata_options {
    http_tokens                 = "required" # IMDSv2
    http_put_response_hop_limit = 2          # EKS AL2023 기본값 — 컨테이너에서 IMDS 가 필요한 컴포넌트 대비
  }

  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      volume_size           = each.value.disk_gb
      volume_type           = "gp3"
      encrypted             = true
      delete_on_termination = true
    }
  }

  tag_specifications {
    resource_type = "instance"
    tags          = { Name = "${local.name}-eks-${each.key}" }
  }
  tag_specifications {
    resource_type = "volume"
    tags          = { Name = "${local.name}-eks-${each.key}" }
  }
}

resource "aws_eks_node_group" "this" {
  for_each = var.node_groups

  cluster_name    = aws_eks_cluster.this.name
  node_group_name = each.key
  node_role_arn   = aws_iam_role.node.arn
  subnet_ids      = local.app_subnet_ids
  version         = aws_eks_cluster.this.version

  ami_type       = "AL2023_x86_64_STANDARD"
  capacity_type  = "ON_DEMAND"
  instance_types = each.value.instance_types

  launch_template {
    id      = aws_launch_template.node[each.key].id
    version = aws_launch_template.node[each.key].latest_version
  }

  scaling_config {
    min_size     = each.value.min_size
    desired_size = each.value.desired_size
    max_size     = each.value.max_size
  }

  update_config {
    max_unavailable = 1
  }

  labels = each.value.labels

  dynamic "taint" {
    for_each = each.value.taints
    content {
      key    = taint.value.key
      value  = taint.value.value
      effect = taint.value.effect
    }
  }

  lifecycle {
    ignore_changes = [scaling_config[0].desired_size]
  }

  # CNI · kube-proxy · Pod Identity 에이전트가 먼저 있어야 노드가 Ready 가 된다
  depends_on = [
    aws_iam_role_policy_attachment.node,
    aws_eks_addon.before_nodes,
  ]
}
