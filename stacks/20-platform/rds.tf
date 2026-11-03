# RDS MySQL — ERD 하나, DB 하나 (플랜 4-4절 · D5)
# 연결 규칙: 여기서는 "RDS ← SSM 중계"만. "RDS ← EKS 노드"는 30-eks, "RDS ← ECS 태스크"는 35-web 이 만든다

resource "aws_db_subnet_group" "this" {
  name       = "${local.name}-db"
  subnet_ids = local.db_subnet_ids
}

resource "aws_db_parameter_group" "this" {
  name   = "${local.name}-mysql84"
  family = "mysql8.4"

  parameter {
    name  = "time_zone"
    value = "Asia/Seoul"
  }
  parameter {
    name  = "character_set_server"
    value = "utf8mb4"
  }
  parameter {
    name  = "collation_server"
    value = "utf8mb4_0900_ai_ci"
  }
  # 슬로 쿼리 로그 → CloudWatch (enabled_cloudwatch_logs_exports)
  parameter {
    name  = "slow_query_log"
    value = "1"
  }
  parameter {
    name  = "long_query_time"
    value = "1"
  }
  parameter {
    name  = "log_output"
    value = "FILE"
  }
}

resource "aws_security_group" "rds" {
  name        = "${local.name}-rds"
  description = "RDS MySQL"
  vpc_id      = local.net.vpc_id
  tags        = { Name = "${local.name}-rds" }
}

# 운영자 DB 포트 포워딩 (SSM 중계 → RDS)
resource "aws_vpc_security_group_ingress_rule" "rds_from_relay" {
  security_group_id            = aws_security_group.rds.id
  description                  = "MySQL from SSM relay (port forwarding)"
  ip_protocol                  = "tcp"
  from_port                    = 3306
  to_port                      = 3306
  referenced_security_group_id = local.relay_sg_id
}

# 스키마 마이그레이션(db-schema 저장소의 Flyway CI 잡 — 런북 5-B-2).
# Runner SG 는 일반 · 보호 Runner 가 함께 쓴다(빌드 Runner 는 별도 SG runner-build — 여기 없음) → 일반 Runner 도 네트워크로는 닿지만,
# 접속 계정(금고 tetra/dev/db/migrator)은 보호 Runner 역할만 읽을 수 있다(일반 Runner 는 ReadOnly — GetSecretValue 없음)
resource "aws_vpc_security_group_ingress_rule" "rds_from_runner" {
  security_group_id            = aws_security_group.rds.id
  description                  = "MySQL from GitLab runners (schema migration)"
  ip_protocol                  = "tcp"
  from_port                    = 3306
  to_port                      = 3306
  referenced_security_group_id = local.runner_sg_id
}

resource "aws_db_instance" "this" {
  identifier     = "${local.name}-mysql"
  engine         = "mysql"
  engine_version = var.rds.engine_version
  instance_class = var.rds.instance_class

  allocated_storage     = var.rds.allocated_storage
  max_allocated_storage = var.rds.max_allocated_storage # 디스크가 차면 여기까지 자동 확장
  storage_type          = "gp3"
  storage_encrypted     = true

  multi_az               = var.rds.multi_az
  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [aws_security_group.rds.id]
  publicly_accessible    = false
  parameter_group_name   = aws_db_parameter_group.this.name

  db_name                     = var.rds.db_name
  username                    = var.rds.master_username
  manage_master_user_password = true # 마스터 비밀번호는 AWS 가 Secrets Manager 에 만들고 교체한다

  backup_retention_period   = var.rds.backup_retention_days
  backup_window             = var.rds.backup_window
  maintenance_window        = var.rds.maintenance_window
  copy_tags_to_snapshot     = true
  deletion_protection       = true
  skip_final_snapshot       = false
  final_snapshot_identifier = "${local.name}-mysql-final"

  auto_minor_version_upgrade            = true
  enabled_cloudwatch_logs_exports       = ["error", "slowquery"]
  performance_insights_enabled          = true
  performance_insights_retention_period = 7 # 무료 보관 기간

  apply_immediately = false # 설정 변경은 유지 관리 시간에 (재시작이 필요한 변경으로 서비스가 끊기지 않게)

  lifecycle {
    prevent_destroy = true
  }
}

# RDS 로그 그룹 (enabled_cloudwatch_logs_exports) — RDS 가 만들면 보관이 무기한이라 Terraform 이 보관을 정한다 (2026-11-03)
# error 는 RDS 가 이미 만들어 가져오고(import), slowquery 는 아직 없어(1초 이상 쿼리 없음) 미리 만든다
resource "aws_cloudwatch_log_group" "rds" {
  for_each          = toset(["error", "slowquery"])
  name              = "/aws/rds/instance/${aws_db_instance.this.identifier}/${each.key}"
  retention_in_days = module.retention.days.rds_logs
}

import {
  to = aws_cloudwatch_log_group.rds["error"]
  id = "/aws/rds/instance/${aws_db_instance.this.identifier}/error"
}
