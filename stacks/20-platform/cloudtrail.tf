# CloudTrail — 관리 이벤트 전부 + 감사 버킷 객체의 S3 데이터 이벤트(누가 감사 기록을 읽고 · 쓰고 · 지웠는지) (2026-11-02 결정)
# 보관 2년(log_buckets.tf cloudtrail) — SSM 포트 포워딩 접속 기록(StartSession) 2년을 겸한다
# CloudWatch Logs 연동 없음, KMS 없음(SSE-S3)

locals {
  trail_name = "${local.name}-management"
  # 버킷 정책이 트레일보다 먼저 있어야 해서(트레일 생성 때 버킷 권한 확인) ARN 은 문자열로 만든다
  trail_arn = "arn:aws:cloudtrail:${var.region}:${var.account_id}:trail/${local.trail_name}"
}

# log_buckets.tf 의 cloudtrail 버킷 정책에 합친다 (log_bucket_policies)
data "aws_iam_policy_document" "cloudtrail_bucket" {
  statement {
    sid       = "CloudTrailAclCheck"
    actions   = ["s3:GetBucketAcl"]
    resources = [aws_s3_bucket.log_bucket["cloudtrail"].arn]
    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }
  }

  statement {
    sid       = "CloudTrailWrite"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.log_bucket["cloudtrail"].arn}/AWSLogs/${var.account_id}/*"]
    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "s3:x-amz-acl"
      values   = ["bucket-owner-full-control"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }
  }
}

resource "aws_cloudtrail" "this" {
  name                          = local.trail_name
  s3_bucket_name                = aws_s3_bucket.log_bucket["cloudtrail"].id
  is_multi_region_trail         = true # API 기본값은 단일 리전
  include_global_service_events = true # IAM · STS · CloudFront
  enable_log_file_validation    = true # AWSLogs/<계정>/CloudTrail-Digest/ — 로그와 같은 기간 남는다

  # event_selector 와 advanced_event_selector 는 함께 못 쓴다 → 관리 이벤트도 advanced 로
  advanced_event_selector {
    name = "Management events"
    field_selector {
      field  = "eventCategory"
      equals = ["Management"]
    }
  }

  advanced_event_selector {
    name = "S3 data events - audit bucket objects"
    field_selector {
      field  = "eventCategory"
      equals = ["Data"]
    }
    field_selector {
      field  = "resources.type"
      equals = ["AWS::S3::Object"]
    }
    field_selector {
      field       = "resources.ARN"
      starts_with = ["${aws_s3_bucket.log_bucket["audit"].arn}/"]
    }
  }

  depends_on = [aws_s3_bucket_policy.log_bucket]
}
