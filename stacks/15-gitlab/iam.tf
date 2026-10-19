# EC2 5대의 역할 — 역할은 EC2 단위라서 Runner 를 3대로 나눠 권한을 분리한다 (플랜 5-5절)

data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

locals {
  roles = toset(["gitlab", "runner-general", "runner-protected", "runner-build", "ssm-relay"])
}

resource "aws_iam_role" "this" {
  for_each           = local.roles
  name               = "${local.name}-${each.key}"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

resource "aws_iam_instance_profile" "this" {
  for_each = local.roles
  name     = "${local.name}-${each.key}"
  role     = aws_iam_role.this[each.key].name
}

# 4대 공통: SSM 으로 접속 가능 (에이전트 등록)
resource "aws_iam_role_policy_attachment" "ssm_core" {
  for_each   = local.roles
  role       = aws_iam_role.this[each.key].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# 4대 공통: SSM 셸 세션 기록을 로그 그룹에 쓴다 (ssm.tf)
data "aws_iam_policy_document" "session_logs" {
  statement {
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogStreams"]
    resources = ["${aws_cloudwatch_log_group.ssm_sessions.arn}:*"]
  }
  statement {
    actions   = ["logs:DescribeLogGroups"]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "session_logs" {
  for_each = local.roles
  name     = "ssm-session-logs"
  role     = aws_iam_role.this[each.key].id
  policy   = data.aws_iam_policy_document.session_logs.json
}

# ---------- GitLab 서버 ----------
data "aws_iam_policy_document" "gitlab" {
  # 오브젝트 저장소 · 백업 (키 없이 인스턴스 역할로)
  statement {
    actions   = ["s3:ListBucket", "s3:GetBucketLocation", "s3:ListBucketMultipartUploads"]
    resources = [aws_s3_bucket.gitlab.arn]
  }
  statement {
    actions = [
      "s3:GetObject", "s3:PutObject", "s3:DeleteObject",
      "s3:AbortMultipartUpload", "s3:ListMultipartUploadParts",
    ]
    resources = ["${aws_s3_bucket.gitlab.arn}/*"]
  }
  # gitlab-secrets.json · gitlab.rb 백업을 Secrets Manager 에 넣는다 (tetra/<env>/gitlab/* 만)
  statement {
    actions = [
      "secretsmanager:CreateSecret", "secretsmanager:PutSecretValue",
      "secretsmanager:DescribeSecret", "secretsmanager:GetSecretValue",
    ]
    resources = ["arn:aws:secretsmanager:${var.region}:${var.account_id}:secret:tetra/${var.env}/gitlab/*"]
  }
}

resource "aws_iam_role_policy" "gitlab" {
  name   = "gitlab-storage"
  role   = aws_iam_role.this["gitlab"].id
  policy = data.aws_iam_policy_document.gitlab.json
}

# ---------- 일반 Runner: 읽기 + plan 잠금 + ECR push ----------
# MR·작업 브랜치의 리뷰 안 된 코드가 이 권한으로 실행된다 → 인프라를 바꾸는 권한은 주지 않는다
resource "aws_iam_role_policy_attachment" "runner_general_readonly" {
  role       = aws_iam_role.this["runner-general"].name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

data "aws_iam_policy_document" "runner_general" {
  # terraform plan 도 state 잠금 파일(.tflock)을 쓴다
  statement {
    actions   = ["s3:PutObject", "s3:DeleteObject"]
    resources = ["arn:aws:s3:::${var.state_bucket}/*.tflock"]
  }
  # 이미지 · 차트 push (tetra/* 저장소만)
  statement {
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }
  statement {
    actions = [
      "ecr:BatchCheckLayerAvailability", "ecr:InitiateLayerUpload", "ecr:UploadLayerPart",
      "ecr:CompleteLayerUpload", "ecr:PutImage", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer",
    ]
    resources = ["arn:aws:ecr:${var.region}:${var.account_id}:repository/tetra/*"]
  }
}

resource "aws_iam_role_policy" "runner_general" {
  name   = "plan-lock-and-ecr-push"
  role   = aws_iam_role.this["runner-general"].id
  policy = data.aws_iam_policy_document.runner_general.json
}

# ---------- 빌드 Runner: 앱 이미지 빌드 · Testcontainers (2026-10-19) ----------
# Docker-in-Docker 를 위해 privileged 로 등록한다 → job 이 호스트를 장악할 수 있다고 보고 권한을 최소로:
# ECR push(tetra/*)만. 일반 Runner 의 ReadOnlyAccess · state 잠금은 주지 않는다.
# 앱 저장소(tetra/app 그룹)에만 등록해 infra 저장소의 job 과 호스트를 나눠 쓰지 않는다 (런북 3단계 추가분).
data "aws_iam_policy_document" "runner_build" {
  statement {
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }
  statement {
    actions = [
      "ecr:BatchCheckLayerAvailability", "ecr:InitiateLayerUpload", "ecr:UploadLayerPart",
      "ecr:CompleteLayerUpload", "ecr:PutImage", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer",
      "ecr:DescribeImages",
    ]
    resources = ["arn:aws:ecr:${var.region}:${var.account_id}:repository/tetra/*"]
  }
}

resource "aws_iam_role_policy" "runner_build" {
  name   = "ecr-push"
  role   = aws_iam_role.this["runner-build"].id
  policy = data.aws_iam_policy_document.runner_build.json
}

# ---------- 보호 Runner: apply · 배포 ----------
# terraform apply 가 VPC · EKS · RDS · IAM 등 거의 모든 것을 만들므로 관리자 권한을 준다.
# 대신 GitLab 에서 이 Runner 를 "Protected" 로 등록해 보호 브랜치·태그 job 만 실행하게 한다 (3-B).
# 플랜의 ci-terraform-apply · ci-ecs-deploy · ci-front-deploy · ci-workflows-apply 를 이 역할 하나가 맡는다.
resource "aws_iam_role_policy_attachment" "runner_protected_admin" {
  role       = aws_iam_role.this["runner-protected"].name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}
