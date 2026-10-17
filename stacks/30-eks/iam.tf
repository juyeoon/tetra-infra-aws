# 클러스터 · 노드 역할. Pod 별 권한은 pod_identity.tf
# vpc-cni 는 노드 역할(AmazonEKS_CNI_Policy)로 동작시킨다 — 노드가 붙기 전에 CNI 가 먼저 떠야 해서
# Pod Identity(에이전트도 Pod)에 기대지 않는다. Karpenter 공식 노드 역할도 같은 4개 정책을 붙인다.

data "aws_iam_policy_document" "eks_assume" {
  statement {
    actions = ["sts:AssumeRole", "sts:TagSession"]
    principals {
      type        = "Service"
      identifiers = ["eks.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "cluster" {
  name               = "${local.name}-eks-cluster"
  assume_role_policy = data.aws_iam_policy_document.eks_assume.json
}

resource "aws_iam_role_policy_attachment" "cluster" {
  role       = aws_iam_role.cluster.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
}

locals {
  node_policies = [
    "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy",
    "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy",
    "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryPullOnly",
    "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore", # 노드 셸은 SSH 없이 SSM
  ]
}

# 관리형 노드 그룹(system · redis)용 — EKS 가 이 역할의 Access entry(EC2_LINUX)를 알아서 만든다
resource "aws_iam_role" "node" {
  name               = "${local.name}-eks-node"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

resource "aws_iam_role_policy_attachment" "node" {
  for_each   = toset(local.node_policies)
  role       = aws_iam_role.node.name
  policy_arn = each.value
}

# Karpenter 가 띄우는 app 노드용 — 관리형 노드 그룹과 분리(Access entry 는 access.tf 에서 직접)
# 인스턴스 프로파일은 Karpenter 가 EC2NodeClass 의 role 로 만든다(컨트롤러 정책에 권한 있음)
resource "aws_iam_role" "karpenter_node" {
  name               = "${local.name}-karpenter-node"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

resource "aws_iam_role_policy_attachment" "karpenter_node" {
  for_each   = toset(local.node_policies)
  role       = aws_iam_role.karpenter_node.name
  policy_arn = each.value
}
