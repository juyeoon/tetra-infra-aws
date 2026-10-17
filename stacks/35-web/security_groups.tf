# 보안 그룹 (다이어그램 9쪽 · 플랜 7절). 규칙은 별도 리소스로만 — inline 금지.
#   portal-alb  : 443 · 80 ← 인터넷          → 8080 portal-task
#   console-alb : 443 ← SSM 중계만 (운영자 포트 포워딩, 4-6-2절) → 8080 console-task
#   *-task      : 8080 ← 자기 ALB, 나가는 것은 전부(NAT — Secrets Manager · S3 · SES · Step Functions)

resource "aws_security_group" "alb" {
  for_each    = var.services
  name        = "${local.name}-${each.key}-alb"
  description = "${each.key} ALB"
  vpc_id      = local.vpc_id
  tags        = { Name = "${local.name}-${each.key}-alb" }
}

resource "aws_security_group" "task" {
  for_each    = var.services
  name        = "${local.name}-${each.key}-task"
  description = "${each.key} ECS tasks"
  vpc_id      = local.vpc_id
  tags        = { Name = "${local.name}-${each.key}-task" }
}

# ---------- ALB 인바운드 ----------
resource "aws_vpc_security_group_ingress_rule" "alb_public" {
  for_each = {
    for p in setproduct([for k, s in var.services : k if s.public], [443, 80]) : "${p[0]}-${p[1]}" => { svc = p[0], port = p[1] }
  }
  security_group_id = aws_security_group.alb[each.value.svc].id
  description       = each.value.port == 443 ? "HTTPS from internet" : "HTTP from internet (redirect to HTTPS)"
  ip_protocol       = "tcp"
  from_port         = each.value.port
  to_port           = each.value.port
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_ingress_rule" "alb_from_relay" {
  for_each                     = { for k, s in var.services : k => s if !s.public }
  security_group_id            = aws_security_group.alb[each.key].id
  description                  = "HTTPS from SSM relay (operator port forwarding)"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  referenced_security_group_id = local.relay_sg_id
}

# ---------- ALB → 태스크 ----------
resource "aws_vpc_security_group_egress_rule" "alb_to_task" {
  for_each                     = var.services
  security_group_id            = aws_security_group.alb[each.key].id
  description                  = "To ${each.key} tasks"
  ip_protocol                  = "tcp"
  from_port                    = var.container_port
  to_port                      = var.container_port
  referenced_security_group_id = aws_security_group.task[each.key].id
}

resource "aws_vpc_security_group_ingress_rule" "task_from_alb" {
  for_each                     = var.services
  security_group_id            = aws_security_group.task[each.key].id
  description                  = "From ${each.key} ALB"
  ip_protocol                  = "tcp"
  from_port                    = var.container_port
  to_port                      = var.container_port
  referenced_security_group_id = aws_security_group.alb[each.key].id
}

resource "aws_vpc_security_group_egress_rule" "task_all" {
  for_each          = var.services
  security_group_id = aws_security_group.task[each.key].id
  description       = "All outbound"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# ---------- 남의 SG 에 붙이는 규칙 (뒤 스택이 만든다 — 플랜 3-4절) ----------
resource "aws_vpc_security_group_ingress_rule" "rds_from_task" {
  for_each                     = var.services
  security_group_id            = local.rds_sg_id
  description                  = "MySQL from ${each.key} tasks"
  ip_protocol                  = "tcp"
  from_port                    = 3306
  to_port                      = 3306
  referenced_security_group_id = aws_security_group.task[each.key].id
}
