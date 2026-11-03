# 감사 로그 경로 — Console · Portal stdout 의 JSON 한 줄("log_type":"AUDIT") → 구독 필터 → Firehose → 20-platform 감사 버킷 (2026-11-02 · 11-03 결정)
# 버킷 · 보관(audit-logs/ · audit-errors/ 2년) · CloudTrail 데이터 이벤트는 20-platform(log_buckets.tf · cloudtrail.tf). 여기는 옮기는 길만
# Firehose: 압축 해제(CloudWatch Logs 형식) → 메시지 추출 → 줄 나누기 → JQ 로 tenant_id 파티션 → 줄 구분자 → GZIP. KMS 없음(SSE-S3 = 버킷 기본)
# 동적 파티셔닝은 만든 뒤 끌 수 없다 → 끄려면 스트림 교체
# dt 는 배치 안 가장 오래된 레코드의 도착 시각(KST) 기준이라 자정 무렵 기록이 이웃 날짜에 들어갈 수 있다 → 리포트는 dt ±1일을 읽고 레코드 시각으로 거른다

locals {
  audit_stream_name = "${local.name}-audit"

  # tenant_id 가 12자 소문자 · 숫자(WF5 ValidateInput 과 같은 규칙)가 아니면(없음 · 숫자 · 다른 형식) none — 앱 값이 S3 키에 그대로 들어가지 않게
  # length 검사를 같이 두는 이유: 정규식 $ 는 끝 줄바꿈 앞에서도 맞는다 ("…\n" 차단)
  audit_partition_query = "{tenant_id: (if (.tenant_id | type) == \"string\" and (.tenant_id | length) == 12 and (.tenant_id | test(\"^[a-z0-9]{12}$\")) then .tenant_id else \"none\" end)}"
}

# ---------- Firehose 오류 로그 ----------
# API 로 만들면 로그 그룹 · 스트림을 Firehose 가 만들지 않는다 → 둘 다 미리 (이름은 콘솔이 만드는 형식과 같게)
resource "aws_cloudwatch_log_group" "firehose_audit" {
  name              = "/aws/kinesisfirehose/${local.audit_stream_name}"
  retention_in_days = module.retention.days.firehose_errors # 30 — 운영 목적 (modules/log-retention)
}

resource "aws_cloudwatch_log_stream" "firehose_audit" {
  name           = "DestinationDelivery"
  log_group_name = aws_cloudwatch_log_group.firehose_audit.name
}

# ---------- Firehose → S3 역할 ----------
data "aws_iam_policy_document" "firehose_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["firehose.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [var.account_id]
    }
  }
}

resource "aws_iam_role" "firehose_audit" {
  name               = "${local.name}-firehose-audit"
  assume_role_policy = data.aws_iam_policy_document.firehose_assume.json
}

# Delete 권한 없음 — 감사 기록은 쓰기만 (덮어쓰기도 없다: 객체 이름에 임의 값이 붙는다)
resource "aws_iam_role_policy" "firehose_audit" {
  name = "deliver-audit"
  role = aws_iam_role.firehose_audit.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:GetBucketLocation", "s3:ListBucket", "s3:ListBucketMultipartUploads"]
        Resource = [local.pf.audit_bucket.arn]
      },
      { # 전달 접두사 · 오류 접두사만
        Effect   = "Allow"
        Action   = ["s3:AbortMultipartUpload", "s3:GetObject", "s3:PutObject"]
        Resource = ["${local.pf.audit_bucket.arn}/audit-logs/*", "${local.pf.audit_bucket.arn}/audit-errors/*"]
      },
      {
        Effect   = "Allow"
        Action   = ["logs:PutLogEvents"]
        Resource = [aws_cloudwatch_log_stream.firehose_audit.arn]
      },
    ]
  })
}

# ---------- CloudWatch Logs → Firehose 역할 (구독 필터) ----------
data "aws_iam_policy_document" "cwl_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["logs.amazonaws.com"]
    }
    # 다른 계정 · 리전의 로그가 이 역할을 쓰지 못하게 (CloudWatch Logs 문서 예시 그대로)
    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["arn:aws:logs:${var.region}:${var.account_id}:*"]
    }
  }
}

resource "aws_iam_role" "cwl_to_firehose_audit" {
  name               = "${local.name}-cwl-to-firehose-audit"
  assume_role_policy = data.aws_iam_policy_document.cwl_assume.json
}

resource "aws_iam_role_policy" "cwl_to_firehose_audit" {
  name = "put-audit"
  role = aws_iam_role.cwl_to_firehose_audit.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["firehose:PutRecord", "firehose:PutRecordBatch"]
      Resource = [aws_kinesis_firehose_delivery_stream.audit.arn]
    }]
  })
}

# ---------- 전송 스트림 ----------
resource "aws_kinesis_firehose_delivery_stream" "audit" {
  name        = local.audit_stream_name
  destination = "extended_s3"

  extended_s3_configuration {
    role_arn            = aws_iam_role.firehose_audit.arn
    bucket_arn          = local.pf.audit_bucket.arn
    prefix              = "audit-logs/tenant_id=!{partitionKeyFromQuery:tenant_id}/dt=!{timestamp:yyyy-MM-dd}/"
    error_output_prefix = "audit-errors/!{firehose:error-output-type}/dt=!{timestamp:yyyy-MM-dd}/" # 파티션 키를 못 뽑은 레코드는 압축된 채로 여기
    compression_format  = "GZIP"
    file_extension      = ".jsonl.gz" # 지정하면 기본 .gz 를 대신한다 — .gz 까지 직접
    custom_time_zone    = "Asia/Seoul"
    buffering_size      = 64  # MiB — 동적 파티셔닝 최소값
    buffering_interval  = 900 # 양이 아주 작아 사실상 15분마다 파티션(테넌트 × 날짜)당 파일 1개. 월간 리포트라 지연은 괜찮다

    dynamic_partitioning_configuration {
      enabled = true
    }

    processing_configuration {
      enabled = true

      processors {
        type = "Decompression"
        parameters {
          parameter_name  = "CompressionFormat"
          parameter_value = "GZIP"
        }
      }

      # 구독 필터 봉투(owner · logGroup · logEvents …)를 버리고 message 내용(앱이 쓴 JSON 한 줄)만
      processors {
        type = "CloudWatchLogProcessing"
        parameters {
          parameter_name  = "DataMessageExtraction"
          parameter_value = "true"
        }
      }

      # 메시지 추출은 구독 필터 묶음 하나의 message 들을 \n 으로 이어 레코드 하나로 넘긴다(문서 · 11-03 경로 시험: 두 줄이 통째로 JQ 실패)
      # → JSON 객체마다 레코드로 나눠야 줄마다 파티션이 정해진다. 레코드(묶음) 하나에서 500개까지
      # 처리 순서는 블록 순서가 아니라 Firehose 가 정한다(문서: 나누기 → Lambda → 파티션 키). 압축 해제 · 메시지 추출과의 순서는 문서에 없다 → 경로 시험으로 확인
      processors {
        type = "RecordDeAggregation"
        parameters {
          parameter_name  = "SubRecordType"
          parameter_value = "JSON"
        }
      }

      processors {
        type = "MetadataExtraction"
        parameters {
          parameter_name  = "JsonParsingEngine"
          parameter_value = "JQ-1.6"
        }
        parameters {
          parameter_name  = "MetadataExtractionQuery"
          parameter_value = local.audit_partition_query
        }
      }

      # 레코드 끝에 줄바꿈 — 파일 하나 = JSON Lines
      processors {
        type = "AppendDelimiterToRecord"
      }
    }

    cloudwatch_logging_options {
      enabled         = true
      log_group_name  = aws_cloudwatch_log_group.firehose_audit.name
      log_stream_name = aws_cloudwatch_log_stream.firehose_audit.name
    }
  }

  depends_on = [aws_iam_role_policy.firehose_audit] # 권한이 먼저 있어야 첫 전달이 실패하지 않는다
}

# ---------- 구독 필터 — Console · Portal 앱 로그 그룹마다 1개 (로그 그룹당 한도 5) ----------
# JSON 필드 비교라 평문 로그 줄은 그냥 걸러진다. 대소문자를 구분한다
resource "aws_cloudwatch_log_subscription_filter" "audit" {
  for_each        = var.services
  name            = "audit-to-firehose"
  log_group_name  = aws_cloudwatch_log_group.app[each.key].name
  filter_pattern  = "{ $.log_type = \"AUDIT\" }"
  destination_arn = aws_kinesis_firehose_delivery_stream.audit.arn
  role_arn        = aws_iam_role.cwl_to_firehose_audit.arn

  depends_on = [aws_iam_role_policy.cwl_to_firehose_audit] # 만들 때 CloudWatch Logs 가 시험 레코드를 보낸다 → 권한이 먼저
}
