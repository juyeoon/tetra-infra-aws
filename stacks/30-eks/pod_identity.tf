# Pod Identity — Pod(ServiceAccount)별 AWS 권한. 설치는 7단계 ArgoCD, 역할 · 연결은 여기서 (플랜 3-2 IAM 행)
# 연결은 ServiceAccount 가 아직 없어도 만들 수 있다 → 7단계 차트 값의 ServiceAccount 이름을 아래와 맞춘다.

data "aws_iam_policy_document" "pod_assume" {
  statement {
    actions = ["sts:AssumeRole", "sts:TagSession"]
    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
  }
}

locals {
  # 역할 키 = Namespace/ServiceAccount (ebs-csi 는 애드온 쪽에서 연결 — addons.tf)
  pod_roles = {
    lbc       = { namespace = "kube-system", service_account = "aws-load-balancer-controller" }
    karpenter = { namespace = "kube-system", service_account = "karpenter" }
    eso       = { namespace = "external-secrets", service_account = "external-secrets" }
    grafana   = { namespace = "monitoring", service_account = "grafana" }
    loki      = { namespace = "monitoring", service_account = "loki" }
    ebs-csi   = { namespace = "kube-system", service_account = "ebs-csi-controller-sa" }
  }
}

resource "aws_iam_role" "pod" {
  for_each = local.pod_roles

  name               = "${local.name}-pod-${each.key}"
  assume_role_policy = data.aws_iam_policy_document.pod_assume.json
}

resource "aws_eks_pod_identity_association" "this" {
  for_each = { for k, v in local.pod_roles : k => v if k != "ebs-csi" }

  cluster_name    = aws_eks_cluster.this.name
  namespace       = each.value.namespace
  service_account = each.value.service_account
  role_arn        = aws_iam_role.pod[each.key].arn
}

# ---------- 역할별 권한 ----------

# LB Controller — 공식 정책 그대로(v3.5.0, docs/install/iam_policy.json). 컨트롤러 버전을 올리면 이 파일도 같이
resource "aws_iam_role_policy" "lbc" {
  name   = "aws-load-balancer-controller"
  role   = aws_iam_role.pod["lbc"].id
  policy = file("${path.module}/policies/aws-load-balancer-controller-v3.5.0.json")
}

# Karpenter — 공식 CloudFormation(v1.14.1)의 컨트롤러 정책 6개를 두 개로 묶음(크기 제한 6,144자)
locals {
  karpenter_policy_vars = {
    region        = var.region
    account_id    = var.account_id
    cluster_name  = local.cluster_name
    queue_arn     = aws_sqs_queue.karpenter.arn
    node_role_arn = aws_iam_role.karpenter_node.arn
  }
}

resource "aws_iam_role_policy" "karpenter_node_lifecycle" {
  name   = "karpenter-node-lifecycle"
  role   = aws_iam_role.pod["karpenter"].id
  policy = templatefile("${path.module}/policies/karpenter-node-lifecycle.json.tftpl", local.karpenter_policy_vars)
}

resource "aws_iam_role_policy" "karpenter_integration" {
  name   = "karpenter-integration"
  role   = aws_iam_role.pod["karpenter"].id
  policy = templatefile("${path.module}/policies/karpenter-integration.json.tftpl", local.karpenter_policy_vars)
}

# External Secrets — 발급 API DB 계정 · 이벤트 비밀값 · ArgoCD 저장소 토큰 읽기 + ECR 토큰(차트 OCI)
data "aws_iam_policy_document" "eso" {
  statement {
    actions = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
    resources = [
      for p in var.eso_secret_prefixes : "arn:aws:secretsmanager:${var.region}:${var.account_id}:secret:${p}*"
    ]
  }
  statement {
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }
  statement {
    actions   = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"]
    resources = ["arn:aws:ecr:${var.region}:${var.account_id}:repository/tetra/*"]
  }
}

resource "aws_iam_role_policy" "eso" {
  name   = "external-secrets"
  role   = aws_iam_role.pod["eso"].id
  policy = data.aws_iam_policy_document.eso.json
}

# EBS CSI — AWS 관리형 정책
resource "aws_iam_role_policy_attachment" "ebs_csi" {
  role       = aws_iam_role.pod["ebs-csi"].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
}

# Grafana — CloudWatch 데이터 소스(읽기만)
resource "aws_iam_role_policy_attachment" "grafana" {
  role       = aws_iam_role.pod["grafana"].name
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchReadOnlyAccess"
}

# Loki — 청크 · 인덱스 버킷(20-platform loki_bucket)만. 삭제는 compactor 가 보관 30일 지난 조각을 지울 때 (2026-11-03)
# 버킷은 SSE-S3(AES256)라 KMS 권한은 없다
data "aws_iam_policy_document" "loki" {
  statement {
    actions   = ["s3:ListBucket"]
    resources = [local.loki_bucket_arn]
  }
  statement {
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${local.loki_bucket_arn}/*"]
  }
}

resource "aws_iam_role_policy" "loki" {
  name   = "loki-s3"
  role   = aws_iam_role.pod["loki"].id
  policy = data.aws_iam_policy_document.loki.json
}
