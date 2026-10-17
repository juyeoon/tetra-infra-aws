# EKS 관리형 애드온 6개 — 버전은 tfvars 에 고정 (1.36 기본 버전, 2026-10-17 조회)
# 노드보다 먼저: vpc-cni · kube-proxy · eks-pod-identity-agent (DaemonSet — 노드가 붙자마자 떠야 함)
# 노드 다음:     coredns · aws-ebs-csi-driver · metrics-server (Deployment — 노드가 있어야 Ready)

locals {
  addons_before_nodes = {
    vpc-cni = {
      # NetworkPolicy 켬 — 테넌트 Namespace 기본 차단, 이벤트 API → 이벤트 Redis 만 허용(플랜 4-3절)
      configuration_values = jsonencode({ enableNetworkPolicy = "true" })
    }
    kube-proxy             = { configuration_values = null }
    eks-pod-identity-agent = { configuration_values = null }
  }
  addons_after_nodes = ["coredns", "metrics-server"]
}

resource "aws_eks_addon" "before_nodes" {
  for_each = local.addons_before_nodes

  cluster_name                = aws_eks_cluster.this.name
  addon_name                  = each.key
  addon_version               = var.addon_versions[each.key]
  configuration_values        = each.value.configuration_values
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"
}

resource "aws_eks_addon" "after_nodes" {
  for_each = toset(local.addons_after_nodes)

  cluster_name                = aws_eks_cluster.this.name
  addon_name                  = each.key
  addon_version               = var.addon_versions[each.key]
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"

  depends_on = [aws_eks_node_group.this]
}

# EBS CSI — Prometheus 볼륨(gp3). 권한은 Pod Identity(애드온에 연결)
resource "aws_eks_addon" "ebs_csi" {
  cluster_name                = aws_eks_cluster.this.name
  addon_name                  = "aws-ebs-csi-driver"
  addon_version               = var.addon_versions["aws-ebs-csi-driver"]
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"

  pod_identity_association {
    role_arn        = aws_iam_role.pod["ebs-csi"].arn
    service_account = "ebs-csi-controller-sa"
  }

  depends_on = [aws_eks_node_group.this]
}
