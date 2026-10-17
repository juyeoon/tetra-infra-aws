# ALB 2개 — Portal = 인터넷(public 서브넷), Console = internal(console 서브넷) (플랜 4-6절)
# 접근 로그는 20-platform 로그 버킷의 alb/ 아래 (버킷 정책이 alb/AWSLogs/<계정>/* 만 허용 — prefix 는 "alb" 고정)

resource "aws_lb" "this" {
  for_each           = var.services
  name               = "${local.name}-${each.key}"
  load_balancer_type = "application"
  internal           = !each.value.public
  subnets            = local.alb_subnet_ids[each.key]
  security_groups    = [aws_security_group.alb[each.key].id]

  enable_deletion_protection = true # 지우려면 false 로 apply 한 번 → 제거 apply
  drop_invalid_header_fields = true
  idle_timeout               = 60

  access_logs {
    bucket  = local.pf.logs_bucket
    prefix  = "alb"
    enabled = true
  }

  tags = { Name = "${local.name}-${each.key}" }
}

resource "aws_lb_target_group" "this" {
  for_each             = var.services
  name                 = "${local.name}-${each.key}"
  vpc_id               = local.vpc_id
  target_type          = "ip" # Fargate(awsvpc)
  protocol             = "HTTP"
  port                 = var.container_port
  deregistration_delay = 30 # 앱의 graceful shutdown 시간보다 길게

  health_check {
    path                = each.value.health_check_path
    matcher             = "200"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  tags = { Name = "${local.name}-${each.key}" }
}

resource "aws_lb_listener" "https" {
  for_each          = var.services
  load_balancer_arn = aws_lb.this[each.key].arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = aws_acm_certificate_validation.this[each.key].certificate_arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.this[each.key].arn
  }
}

resource "aws_lb_listener" "http_redirect" {
  for_each          = { for k, s in var.services : k => s if s.public }
  load_balancer_arn = aws_lb.this[each.key].arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "redirect"
    redirect {
      protocol    = "HTTPS"
      port        = "443"
      status_code = "HTTP_301"
    }
  }
}
