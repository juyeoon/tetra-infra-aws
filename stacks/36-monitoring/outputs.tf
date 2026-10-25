# infra-k8s(TargetGroupBinding)와 운영자 확인이 읽는 값

output "prometheus_target_group_arn" {
  description = "infra-k8s platform/prometheus-nlb TargetGroupBinding 의 targetGroupARN 에 적는다"
  value       = aws_lb_target_group.prometheus.arn
}

output "prometheus_nlb_dns_name" {
  value = aws_lb.prometheus.dns_name
}

output "prometheus_url" {
  description = "Console · Portal 이 쓰는 주소 — 35-web prometheus_url 과 같아야 한다"
  value       = "http://${aws_route53_record.prometheus.name}:${var.prometheus_port}"
}

output "internal_zone_id" {
  value = aws_route53_zone.internal.zone_id
}
