# Access entry — 누가 kubectl 로 클러스터 안을 보고 바꿀 수 있나 (런북 6-0, 2026-10-17 확정)
# 사람: 관리자 목록(sesac11 · JYP). CI Runner 는 넣지 않는다 — 이 스택은 AWS 리소스만, 클러스터 안은 ArgoCD 가.
# 관리형 노드 그룹의 노드 역할 Access entry 는 EKS 가 만든다. Karpenter 노드 역할만 여기서.
# Lambda(읽기, JYP)는 ops-workflows 가 만든다.

resource "aws_eks_access_entry" "admin" {
  for_each = toset(var.admin_principal_arns)

  cluster_name  = aws_eks_cluster.this.name
  principal_arn = each.value
  type          = "STANDARD"
}

resource "aws_eks_access_policy_association" "admin" {
  for_each = aws_eks_access_entry.admin

  cluster_name  = aws_eks_cluster.this.name
  principal_arn = each.value.principal_arn
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"

  access_scope {
    type = "cluster"
  }
}

resource "aws_eks_access_entry" "karpenter_node" {
  cluster_name  = aws_eks_cluster.this.name
  principal_arn = aws_iam_role.karpenter_node.arn
  type          = "EC2_LINUX"
}
