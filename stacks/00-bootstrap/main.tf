# Terraform state 버킷 — 10-network · 20-platform · ops-workflows 가 모두 여기에 state 를 둔다
# 키 규칙: tetra/<env>/<stack>.tfstate , 이 스택 자신은 tetra/bootstrap.tfstate (backend.tf 참고)

resource "aws_s3_bucket" "tfstate" {
  bucket = "tetra-tfstate-${var.account_id}"

  # 지워지면 모든 스택의 기록이 사라진다
  lifecycle {
    prevent_destroy = true
  }
}

# 덮어쓴 state 의 이전 판을 남긴다 — 잘못된 apply 후 되돌리기용
resource "aws_s3_bucket_versioning" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  versioning_configuration {
    status = "Enabled"
  }
}

# state 에는 비밀값이 평문으로 남을 수 있어 KMS 로 암호화 (AWS 관리형 키 aws/s3 — 별도 비용 없음)
resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "aws:kms"
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# 이전 판이 끝없이 쌓이지 않게 정리 (현재 판은 건드리지 않음)
resource "aws_s3_bucket_lifecycle_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  rule {
    id     = "expire-noncurrent-state"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = var.noncurrent_version_days
    }
  }

  depends_on = [aws_s3_bucket_versioning.tfstate]
}

# HTTPS 가 아닌 접근은 거부
data "aws_iam_policy_document" "tfstate" {
  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.tfstate.arn, "${aws_s3_bucket.tfstate.arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  policy = data.aws_iam_policy_document.tfstate.json

  depends_on = [aws_s3_bucket_public_access_block.tfstate]
}
