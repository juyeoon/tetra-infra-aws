# GitLab 오브젝트 저장소 — 백업 · 아티팩트 · LFS · 업로드 (접두사로 구분, 플랜 5-5절)
resource "aws_s3_bucket" "gitlab" {
  bucket = "tetra-gitlab-${var.account_id}"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "gitlab" {
  bucket = aws_s3_bucket.gitlab.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "aws:kms"
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "gitlab" {
  bucket = aws_s3_bucket.gitlab.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# gitlab-backup 결과(backups/)만 오래된 것부터 정리
resource "aws_s3_bucket_lifecycle_configuration" "gitlab" {
  bucket = aws_s3_bucket.gitlab.id

  rule {
    id     = "expire-old-backups"
    status = "Enabled"

    filter {
      prefix = "backups/"
    }

    expiration {
      days = var.backup_expire_days
    }
  }
}

data "aws_iam_policy_document" "gitlab_bucket" {
  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.gitlab.arn, "${aws_s3_bucket.gitlab.arn}/*"]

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

resource "aws_s3_bucket_policy" "gitlab" {
  bucket     = aws_s3_bucket.gitlab.id
  policy     = data.aws_iam_policy_document.gitlab_bucket.json
  depends_on = [aws_s3_bucket_public_access_block.gitlab]
}
