# Prometheus 내부 NLB — ECS 의 Console · Portal 이 EKS 안 Prometheus 를 조회한다 (2026-10-26)
# NLB · 리스너 · 대상 그룹은 여기, 대상(Prometheus Pod IP) 등록은 infra-k8s TargetGroupBinding(LBC)

resource "aws_lb" "prometheus" {
  name               = "${local.name}-prometheus-nlb"
  load_balancer_type = "network"
  internal           = true
  subnets            = local.nlb_subnet_ids
  security_groups    = [aws_security_group.prometheus_nlb.id] # NLB SG 는 생성 때만 붙일 수 있다

  enable_deletion_protection       = true # 지우려면 false 로 apply 한 번 → 제거 apply
  enable_cross_zone_load_balancing = true # Prometheus 는 단일 Pod · 단일 AZ — 다른 AZ 의 NLB 노드로 온 요청도 보낸다

  tags = { Name = "${local.name}-prometheus-nlb" }
}

# 대상 등록은 infra-k8s platform/prometheus-nlb TargetGroupBinding(LBC). 교체되면 ARN 이 바뀌므로 infra-k8s 도 같이 고친다
resource "aws_lb_target_group" "prometheus" {
  name                 = "${local.name}-prometheus"
  vpc_id               = local.vpc_id
  target_type          = "ip"
  protocol             = "TCP"
  port                 = var.prometheus_port
  deregistration_delay = 30
  preserve_client_ip   = "false" # 노드 SG 규칙 9090 ← NLB SG 가 이 전제로 성립한다 — true 로 바꾸면 소스가 태스크 IP 가 되어 막힌다

  health_check {
    protocol            = "HTTP"
    path                = "/-/ready"
    port                = "traffic-port"
    matcher             = "200"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  tags = { Name = "${local.name}-prometheus" }
}

resource "aws_lb_listener" "prometheus" {
  load_balancer_arn = aws_lb.prometheus.arn
  port              = var.prometheus_port
  protocol          = "TCP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.prometheus.arn
  }
}
