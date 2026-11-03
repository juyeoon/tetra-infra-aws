# ECS Fargate — Portal · Console (화면 + API 한 이미지, React 빌드를 Spring Boot 가 서빙 — 플랜 4-6절)
# Terraform 은 클러스터 · 서비스 · "첫" 태스크 정의(임시 이미지)만 만든다. 서비스의 task_definition 은 Terraform 이 되돌리지 않는다.
# 앱 배포는 CI 가 패밀리 최신 리비전을 복사해 이미지만 바꿔 등록한다(Console CI 확인 2026-10-26, Portal CI 는 확인 필요).
# environment · secrets · logConfiguration 을 바꾸면 apply:web 뒤 각 앱의 배포 job 을 한 번 다시 실행해야 실제 태스크에 반영된다 (백엔드 약속 문서).

resource "aws_ecs_cluster" "this" {
  name = local.name

  setting {
    name  = "containerInsights"
    value = "enabled"
  }
}

resource "aws_ecs_cluster_capacity_providers" "this" {
  cluster_name       = aws_ecs_cluster.this.name
  capacity_providers = ["FARGATE"]

  default_capacity_provider_strategy {
    capacity_provider = "FARGATE"
    weight            = 1
  }
}

resource "aws_cloudwatch_log_group" "app" {
  for_each          = var.services
  name              = "/ecs/${local.name}/${each.key}"
  retention_in_days = module.retention.days.ecs_app # 30 — 운영 목적 (modules/log-retention). 감사 줄은 구독 필터로 감사 버킷에 2년 (audit_logs.tf)
}

locals {
  # 금고 JSON {"username","password","host","port","dbname"} 에서 두 키만 환경변수로 — 접두사_USERNAME / 접두사_PASSWORD
  container_secrets = {
    for k, s in var.services : k => concat(
      flatten([
        for prefix, secret in s.db_secrets : [
          { name = "${prefix}_USERNAME", valueFrom = "${local.pf.db_secret_arns[secret]}:username::" },
          { name = "${prefix}_PASSWORD", valueFrom = "${local.pf.db_secret_arns[secret]}:password::" },
        ]
      ]),
      # 앱 비밀값 — "<금고 키>:<JSON 키>" (secrets.tf)
      [for env_name, ref in s.app_secrets : {
        name      = env_name
        valueFrom = "${local.app_secret_arns[split(":", ref)[0]]}:${split(":", ref)[1]}::"
      }]
    )
  }

  # 공통 + 서비스별(tfvars environment). 이름은 앱 application.yml 의 ${…} 와 같아야 한다 — console 저장소 기준
  # JVM 메모리(-XX:MaxRAMPercentage=75) · 시간대는 이미지 ENTRYPOINT 가 정한다
  container_environment = {
    for k, s in var.services : k => [
      for name, value in merge({
        TETRA_ENV      = var.env
        DB_URL         = local.jdbc_url
        SERVER_PORT    = tostring(var.container_port)
        APP_PUBLIC_URL = "https://${s.domain}"
        AWS_REGION     = var.region
        TZ             = "Asia/Seoul"
        PROMETHEUS_URL = var.prometheus_url
      }, s.environment, lookup(local.monitoring_environment, k, {}), lookup(local.report_environment, k, {})) : { name = name, value = value }
    ]
  }

  # 운영자 리포트(OPS-09) 버킷 — 20-platform 이 만든 이름(계정 ID 포함)이라 tfvars 가 아니라 remote state 에서. tetra.report.operator-bucket
  report_environment = {
    console = {
      REPORT_OPERATOR_BUCKET = local.pf.operator_logs_bucket.name
    }
  }

  # OPS-05 트래픽 모니터링 — Console 만. 리전은 공통 AWS_REGION
  # 발급 ALB 는 35-web 이 만들지 않으므로 이름만 넘긴다 → API 가 실행 중에 DescribeLoadBalancers 로 ARN 을 찾는다
  # (ALB 가 없어도 plan:web · 드리프트 검사가 실패하지 않고, ALB 가 다시 만들어져도 재배포 없이 따라간다)
  monitoring_environment = {
    console = {
      MONITORING_ISSUANCE_ALB_NAME = var.issuance_alb_name
      MONITORING_CONSOLE_ALB       = aws_lb.this["console"].arn_suffix # CloudWatch LoadBalancer 차원
      MONITORING_PORTAL_ALB        = aws_lb.this["portal"].arn_suffix
      MONITORING_CONSOLE_TG_ARN    = aws_lb_target_group.this["console"].arn # DescribeTargetHealth
      MONITORING_PORTAL_TG_ARN     = aws_lb_target_group.this["portal"].arn
      MONITORING_CONSOLE_TG        = aws_lb_target_group.this["console"].arn_suffix # CloudWatch TargetGroup 차원
      MONITORING_PORTAL_TG         = aws_lb_target_group.this["portal"].arn_suffix
      MONITORING_RDS_ID            = local.rds_identifier
      MONITORING_ECS_CLUSTER       = aws_ecs_cluster.this.name
      MONITORING_ECS_SERVICES      = join(",", keys(var.services))
      MONITORING_DLQ_NAMES         = join(",", var.monitoring_dlq_names) # CloudWatch AWS/SQS QueueName 차원
    }
  }
}

resource "aws_ecs_task_definition" "this" {
  for_each                 = var.services
  family                   = "${local.name}-${each.key}"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = each.value.cpu
  memory                   = each.value.memory
  execution_role_arn       = aws_iam_role.execution[each.key].arn
  task_role_arn            = aws_iam_role.task[each.key].arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64" # 이미지는 linux/amd64 로 빌드 (플랜 5-2절)
  }

  container_definitions = jsonencode([{
    name         = "app"
    image        = var.bootstrap_image
    essential    = true
    portMappings = [{ containerPort = var.container_port, protocol = "tcp" }]
    environment  = local.container_environment[each.key]
    secrets      = local.container_secrets[each.key]
    stopTimeout  = 30
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.app[each.key].name
        awslogs-region        = var.region
        awslogs-stream-prefix = "app"
        # 계정 기본값(non-blocking)에 기대지 않고 명시 — blocking 은 CloudWatch Logs 가 막히면 stdout 쓰기가 멈춰 헬스체크 실패로 이어진다
        # 버퍼(기본 10m)가 차면 그 로그는 버려진다 → 25m 로 여유. 감사 줄도 stdout 이라 같은 위험을 진다 (2026-11-03 결정)
        mode            = "non-blocking"
        max-buffer-size = "25m"
      }
    }
  }])
}

resource "aws_ecs_service" "this" {
  for_each               = var.services
  name                   = each.key
  cluster                = aws_ecs_cluster.this.id
  task_definition        = aws_ecs_task_definition.this[each.key].arn
  desired_count          = each.value.desired_count
  launch_type            = "FARGATE"
  platform_version       = "LATEST"
  enable_execute_command = true
  propagate_tags         = "SERVICE"

  health_check_grace_period_seconds  = var.health_check_grace_seconds
  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200

  deployment_circuit_breaker {
    enable   = true
    rollback = true # 새 리비전이 헬스체크에 실패하면 이전 리비전으로
  }

  network_configuration {
    subnets          = local.net.subnet_ids_by_tier[each.key]
    security_groups  = [aws_security_group.task[each.key].id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.this[each.key].arn
    container_name   = "app"
    container_port   = var.container_port
  }

  depends_on = [aws_lb_listener.https]

  lifecycle {
    ignore_changes = [task_definition, desired_count] # 이후 CI(배포) · 사람(태스크 수)이 바꾼다
  }
}
