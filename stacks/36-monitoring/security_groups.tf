# 보안 그룹 (플랜 7절). 규칙은 별도 리소스로만 — inline 금지.
#   prometheus-nlb : 9090 ← Portal · Console 태스크만 → 9090 Prometheus Pod (target-type ip, 노드 ENI)
# 남의 SG 에 붙이는 규칙(노드 SG 9090 ← NLB)은 뒤 스택인 여기서 만든다 (플랜 3-4절)

resource "aws_security_group" "prometheus_nlb" {
  name        = "${local.name}-prometheus-nlb"
  description = "Prometheus internal NLB"
  vpc_id      = local.vpc_id
  tags        = { Name = "${local.name}-prometheus-nlb" }
}

# ---------- NLB 인바운드 ----------
resource "aws_vpc_security_group_ingress_rule" "nlb_from_task" {
  for_each                     = local.task_sg_ids
  security_group_id            = aws_security_group.prometheus_nlb.id
  description                  = "Prometheus from ${each.key} tasks"
  ip_protocol                  = "tcp"
  from_port                    = var.prometheus_port
  to_port                      = var.prometheus_port
  referenced_security_group_id = each.value
}

# ---------- NLB → Prometheus Pod (헬스체크 포함) ----------
resource "aws_vpc_security_group_egress_rule" "nlb_to_prometheus" {
  security_group_id            = aws_security_group.prometheus_nlb.id
  description                  = "To Prometheus pods"
  ip_protocol                  = "tcp"
  from_port                    = var.prometheus_port
  to_port                      = var.prometheus_port
  referenced_security_group_id = local.node_sg_id
}

# ---------- 남의 SG 에 붙이는 규칙 ----------
resource "aws_vpc_security_group_ingress_rule" "node_from_prometheus_nlb" {
  security_group_id            = local.node_sg_id
  description                  = "Prometheus from internal NLB (target-type ip)"
  ip_protocol                  = "tcp"
  from_port                    = var.prometheus_port
  to_port                      = var.prometheus_port
  referenced_security_group_id = aws_security_group.prometheus_nlb.id
}
