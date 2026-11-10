# 보관 로그 버킷 4개 — 감사 로그 · 운영자 리포트 · CloudTrail · Loki (2026-11-02 결정). 보관 기간은 modules/log-retention
# 버전 관리를 켜 둔다 — 상용화 때 Object Lock 을 켜려면 버전 관리가 켜진 버킷이어야 한다 (Object Lock 은 지금 넣지 않음)
# 암호화 · 퍼블릭 차단 · 정책 작성은 logs.tf 와 같다. 소유권 설정도 logs.tf 처럼 따로 두지 않는다(S3 기본 = 버킷 소유자 강제)
# 감사 버킷 이름은 tetra-audit-logs- 로 시작하지 않는다 — Portal · Console · WF5 역할 권한이 그 접두사 전체에 걸려 있어 Portal 이 감사 기록을 읽게 된다
# 운영자 리포트: Console 코드는 지금 tetra-operator-logs-{env} 고정 이름 → Console MR 에서 설정값으로 바꾼다

locals {
  retention = module.retention.days

  # expire: 수명 주기 규칙 — prefix = null 이면 버킷 전체
  # glacier_ir: 그 버킷 expire 규칙마다 넣는 Glacier IR 전환 일수(같은 필터) — days = 지금 버전, noncurrent_days = 이전 버전, null 이면 전환 없음
  log_buckets = {
    audit = {
      name = "${local.name}-audit-${var.account_id}"
      expire = {
        # 덮어쓰기 없는 기록이라 이전 버전 = 삭제 흔적 → 이전 버전도 감사 기간만큼
        audit-logs   = { prefix = "audit-logs/", days = local.retention.audit, noncurrent_days = local.retention.audit }
        audit-errors = { prefix = "audit-errors/", days = local.retention.audit, noncurrent_days = local.retention.audit }
      }
      glacier_ir = { days = local.retention.glacier_ir_after, noncurrent_days = local.retention.glacier_ir_after } # 이전 버전도 731일 남기므로 함께 옮긴다
    }
    operator_logs = {
      name = "${local.name}-operator-logs-${var.account_id}"
      expire = {
        reports = { prefix = "reports/", days = local.retention.reports, noncurrent_days = local.retention.noncurrent }
      }
      glacier_ir = { days = local.retention.glacier_ir_after, noncurrent_days = null } # 이전 버전은 30일에 지워져 옮기지 않는다
    }
    cloudtrail = {
      name = "${local.name}-cloudtrail-${var.account_id}"
      expire = {
        all = { prefix = null, days = local.retention.cloudtrail, noncurrent_days = local.retention.noncurrent } # 로그 + 다이제스트(검증에 같은 기간 필요)
      }
      glacier_ir = { days = local.retention.glacier_ir_after, noncurrent_days = null } # 이전 버전은 30일에 지워져 옮기지 않는다
    }
    loki = {
      name = "${local.name}-loki-${var.account_id}"
      expire = {
        all = { prefix = null, days = local.retention.loki_bucket, noncurrent_days = local.retention.noncurrent }
      }
      glacier_ir = { days = null, noncurrent_days = null } # 44일에 지워져 Glacier IR 최소 보관 90일보다 짧다
    }
  }

  # 버킷별 정책 문장 — 없는 버킷은 DenyInsecureTransport 만
  log_bucket_policies = {
    cloudtrail = data.aws_iam_policy_document.cloudtrail_bucket.json # cloudtrail.tf
  }
}

resource "aws_s3_bucket" "log_bucket" {
  for_each = local.log_buckets
  bucket   = each.value.name
}

resource "aws_s3_bucket_server_side_encryption_configuration" "log_bucket" {
  for_each = aws_s3_bucket.log_bucket
  bucket   = each.value.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "log_bucket" {
  for_each                = aws_s3_bucket.log_bucket
  bucket                  = each.value.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "log_bucket" {
  for_each = aws_s3_bucket.log_bucket
  bucket   = each.value.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "log_bucket" {
  for_each = aws_s3_bucket.log_bucket
  bucket   = each.value.id

  dynamic "rule" {
    for_each = local.log_buckets[each.key].expire
    content {
      id     = "expire-${rule.key}"
      status = "Enabled"
      filter {
        prefix = rule.value.prefix
      }
      expiration {
        days = rule.value.days
      }
      noncurrent_version_expiration {
        noncurrent_days = rule.value.noncurrent_days
      }
      # [*] — null 이면 블록 없음, 값이 있으면 블록 하나. transition_default_minimum_object_size 는 두지 않는다(기본 = 128KB 미만은 전환 안 함)
      dynamic "transition" {
        for_each = local.log_buckets[each.key].glacier_ir.days[*]
        content {
          days          = transition.value
          storage_class = "GLACIER_IR"
        }
      }
      dynamic "noncurrent_version_transition" {
        for_each = local.log_buckets[each.key].glacier_ir.noncurrent_days[*]
        content {
          noncurrent_days = noncurrent_version_transition.value
          storage_class   = "GLACIER_IR"
        }
      }
    }
  }

  rule {
    id     = "abort-mpu"
    status = "Enabled"
    filter {}
    abort_incomplete_multipart_upload {
      days_after_initiation = local.retention.abort_mpu
    }
  }

  depends_on = [aws_s3_bucket_versioning.log_bucket] # 버전 관리가 먼저 켜져야 이전 버전 규칙이 맞게 적용된다 (provider 문서)
}

data "aws_iam_policy_document" "log_bucket" {
  for_each                = aws_s3_bucket.log_bucket
  source_policy_documents = [for k, doc in local.log_bucket_policies : doc if k == each.key]

  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [each.value.arn, "${each.value.arn}/*"]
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

resource "aws_s3_bucket_policy" "log_bucket" {
  for_each   = aws_s3_bucket.log_bucket
  bucket     = each.value.id
  policy     = data.aws_iam_policy_document.log_bucket[each.key].json
  depends_on = [aws_s3_bucket_public_access_block.log_bucket]
}
