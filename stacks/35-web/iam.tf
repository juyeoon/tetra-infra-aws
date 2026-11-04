# ECS 역할 — 서비스마다 2개
#   실행 역할(execution): ECS 가 태스크를 띄울 때 — 이미지 pull · 로그 · 금고 값을 환경변수로 주입
#   태스크 역할(task)   : 앱 코드가 AWS SDK 로 쓰는 권한 (키 없음 — SDK 기본 자격 증명 체인)
# 권한 근거: 런북 8-1 '태스크 역할 권한' (운영 자동화 flow v1.2 · 물리 ERD 기준)

data "aws_iam_policy_document" "ecs_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [var.account_id]
    }
  }
}

# ---------- 실행 역할 ----------
resource "aws_iam_role" "execution" {
  for_each           = var.services
  name               = "${local.name}-${each.key}-execution"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume.json
}

resource "aws_iam_role_policy_attachment" "execution" {
  for_each   = var.services
  role       = aws_iam_role.execution[each.key].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role_policy" "execution_secrets" {
  for_each = var.services
  name     = "db-secrets"
  role     = aws_iam_role.execution[each.key].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = ["secretsmanager:GetSecretValue"]
      Resource = concat(
        [for k in values(each.value.db_secrets) : local.pf.db_secret_arns[k]],
        distinct([for ref in values(each.value.app_secrets) : local.app_secret_arns[split(":", ref)[0]]])
      )
    }]
  })
}

# ---------- 태스크 역할 ----------
locals {
  s3_storage = "arn:aws:s3:::${var.tenant_bucket_prefixes.storage}*"
  s3_audit   = "arn:aws:s3:::${var.tenant_bucket_prefixes.audit}*"

  # ECS Exec (aws ecs execute-command) — 태스크 안 셸로 디버깅
  ecs_exec_statement = {
    Effect   = "Allow"
    Action   = ["ssmmessages:CreateControlChannel", "ssmmessages:CreateDataChannel", "ssmmessages:OpenControlChannel", "ssmmessages:OpenDataChannel"]
    Resource = "*"
  }

  task_statements = {
    portal = [
      { # WF1-1 배너 업로드 — 테넌트 콘텐츠 버킷
        Effect   = "Allow"
        Action   = ["s3:PutObject"]
        Resource = ["${local.s3_storage}/assets/banners/*"]
      },
      { # 발급 이력 CSV · 리포트 다운로드(presigned URL)
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = ["${local.s3_audit}/*"]
      },
      { # 문의 메일(받는 곳 MAIL_SUPPORT_TO 하나) · 리포트 안내 메일 — 발신은 tetraops.cloud 주소만 (Portal P5, 2026-10-19)
        Effect    = "Allow"
        Action    = ["ses:SendEmail"]
        Resource  = "arn:aws:ses:${var.region}:${var.account_id}:identity/*"
        Condition = { StringLike = { "ses:FromAddress" = "*@${var.ses_from_domain}" } }
      },
    ]
    console = [
      { # 발급 이력 CSV · 리포트 쓰기 · 읽기 (D22)
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject"]
        Resource = ["${local.s3_audit}/*"]
      },
      { # 운영자 리포트(OPS-09) 저장 · 다운로드 presign — 20-platform 운영자 리포트 버킷 (환경변수 REPORT_OPERATOR_BUCKET, ecs.tf)
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject"]
        Resource = ["${local.pf.operator_logs_bucket.arn}/reports/*"]
      },
      { # 월간 리포트가 감사 기록을 S3 에서 직접 읽는다(Athena 없음) — 목록은 audit-logs/ 아래만. audit-errors/ 는 못 본다
        Effect    = "Allow"
        Action    = ["s3:ListBucket"]
        Resource  = [local.pf.audit_bucket.arn]
        Condition = { StringLike = { "s3:prefix" = ["audit-logs/*"] } }
      },
      { # 감사 기록은 읽기만 — 쓰기는 Firehose 역할만 (audit_logs.tf)
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = ["${local.pf.audit_bucket.arn}/audit-logs/*"]
      },
      { # WF1-2 개인키 · WF5 비밀번호 설정 메일 — 발신은 tetraops.cloud 주소만 (SES 샌드박스: 받는 주소도 인증 필요)
        Effect    = "Allow"
        Action    = ["ses:SendEmail", "ses:SendRawEmail"]
        Resource  = "arn:aws:ses:${var.region}:${var.account_id}:identity/*"
        Condition = { StringLike = { "ses:FromAddress" = "*@${var.ses_from_domain}" } }
      },
      { # WF1-2 승인 · WF5 가입 → Step Functions (JYP ops-workflows)
        Effect   = "Allow"
        Action   = ["states:StartExecution"]
        Resource = "arn:aws:states:${var.region}:${var.account_id}:stateMachine:${var.state_machine_prefix}*"
      },
      { # 실행 결과 · OPS-05 이벤트별 실행 상세(단계별 시간 · 실패 단계 — GetExecutionHistory, 2026-10-29)
        # 접두사라 이벤트 4개 + tenant-provision(WF5) — 위 StartExecution 과 같은 범위
        Effect   = "Allow"
        Action   = ["states:DescribeExecution", "states:GetExecutionHistory"]
        Resource = "arn:aws:states:${var.region}:${var.account_id}:execution:${var.state_machine_prefix}*:*"
      },
      { # OPS-05 — 상태 머신별 실행 목록에서 이벤트의 실행을 찾는다
        Effect   = "Allow"
        Action   = ["states:ListExecutions"]
        Resource = "arn:aws:states:${var.region}:${var.account_id}:stateMachine:${var.state_machine_prefix}*"
      },
      { # 결과 큐 수신 · 삭제 — 큐 · DLQ · 큐 정책은 JYP ops-workflows 가 만든다 (2026-10-19 큐 이름 확정)
        # @SqsListener 는 큐 이름으로 받아 GetQueueUrl 로 주소를 찾는다
        Effect   = "Allow"
        Action   = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:ChangeMessageVisibility", "sqs:GetQueueAttributes", "sqs:GetQueueUrl"]
        Resource = "arn:aws:sqs:${var.region}:${var.account_id}:${var.sqs_queue_prefix}*"
      },
      { # OPS-05 트래픽 모니터링 — 지표 · 대상 그룹 · LCU 예약 조회는 리소스 수준 권한이 없어 "*"
        # 이벤트별 대상 그룹은 LBC 가 만든다 → 태그(ingress.k8s.aws/resource)로 이벤트를 찾는다
        # 플랫폼 카드의 발급 ALB LCU 예약 = DescribeCapacityReservation (서비스 참조에 리소스 타입 없음, 2026-11-04 확인)
        Effect = "Allow"
        Action = [
          "cloudwatch:GetMetricData",
          "elasticloadbalancing:DescribeLoadBalancers",
          "elasticloadbalancing:DescribeTargetGroups",
          "elasticloadbalancing:DescribeTargetHealth",
          "elasticloadbalancing:DescribeTags",
          "elasticloadbalancing:DescribeCapacityReservation",
        ]
        Resource = "*"
      },
      { # 식별자를 넘겨 호출해야 한다 (식별자 없이 전체 조회는 거부됨)
        Effect   = "Allow"
        Action   = ["rds:DescribeDBInstances"]
        Resource = "arn:aws:rds:${var.region}:${var.account_id}:db:${local.rds_identifier}"
      },
      {
        Effect   = "Allow"
        Action   = ["ecs:DescribeServices"]
        Resource = [for k in keys(var.services) : "arn:aws:ecs:${var.region}:${var.account_id}:service/${local.name}/${k}"]
      },
    ]
  }
}

resource "aws_iam_role" "task" {
  for_each           = var.services
  name               = "${local.name}-${each.key}-task"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume.json
}

resource "aws_iam_role_policy" "task" {
  for_each = var.services
  name     = "app"
  role     = aws_iam_role.task[each.key].id
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = concat(lookup(local.task_statements, each.key, []), [local.ecs_exec_statement])
  })
}
