# 템플릿 버킷 — 이벤트 타입별 앱 빌드(apps/coupon/). CloudFront 오리진이 아니다(런북 9-1, 플랜 4-4)
#   쓰기: issuance-web CD(보호 Runner) · 읽기: 승인 흐름(WF1-2 copy-template 역할)이 테넌트 버킷 events/live/<id>/ 로 복사
resource "aws_s3_bucket" "templates" {
  bucket = "tetra-templates-${var.env}" # 플랜 · JYP 문서 이름 (tetra-templates-dev)
  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_public_access_block" "templates" {
  bucket                  = aws_s3_bucket.templates.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "templates" {
  bucket = aws_s3_bucket.templates.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "templates" {
  bucket = aws_s3_bucket.templates.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

data "aws_iam_policy_document" "templates" {
  # 승인 흐름(JYP)의 복사 역할이 apps/* 를 읽는다. 역할이 아직 없어도 되게 Principal 대신 조건으로 지정.
  # (같은 계정이라 역할 정책만으로도 읽히지만, 의도를 버킷에 남긴다 — JYP 요청 2026-10-19)
  statement {
    sid       = "CopyTemplateRead"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.templates.arn}/apps/*"]
    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${var.account_id}:root"]
    }
    condition {
      test     = "ArnEquals"
      variable = "aws:PrincipalArn"
      values   = ["arn:aws:iam::${var.account_id}:role/${var.copy_template_role_name}"]
    }
  }

  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.templates.arn, "${aws_s3_bucket.templates.arn}/*"]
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

resource "aws_s3_bucket_policy" "templates" {
  bucket     = aws_s3_bucket.templates.id
  policy     = data.aws_iam_policy_document.templates.json
  depends_on = [aws_s3_bucket_public_access_block.templates]
}
