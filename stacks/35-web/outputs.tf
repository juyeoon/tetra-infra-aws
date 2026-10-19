# 11단계 CI(portal · console 배포)와 운영자 접속이 읽는 값

output "ecs_cluster_name" {
  value = aws_ecs_cluster.this.name
}

output "ecs_service_names" {
  value = { for k, s in aws_ecs_service.this : k => s.name }
}

output "task_definition_families" {
  description = "CI 가 새 리비전을 등록할 이름 — environment · secrets 는 첫 리비전(Terraform)과 같게"
  value       = { for k, t in aws_ecs_task_definition.this : k => t.family }
}

output "execution_role_arns" {
  value = { for k, r in aws_iam_role.execution : k => r.arn }
}

output "task_role_arns" {
  value = { for k, r in aws_iam_role.task : k => r.arn }
}

output "task_security_group_ids" {
  value = { for k, sg in aws_security_group.task : k => sg.id }
}

output "alb_dns_names" {
  value = { for k, lb in aws_lb.this : k => lb.dns_name }
}

output "alb_arns" {
  value = { for k, lb in aws_lb.this : k => lb.arn }
}

output "urls" {
  value = { for k, s in var.services : k => s.public ? "https://${s.domain}" : "https://${s.domain}:8444 (포트 포워딩 + hosts)" }
}

output "console_port_forward_command" {
  description = "PowerShell — hosts 에 127.0.0.1 <console 도메인> 추가 후 https://<console 도메인>:8444"
  value = {
    for k, s in var.services : k =>
    "aws ssm start-session --target ${data.terraform_remote_state.gitlab.outputs.instance_ids["ssm-relay"]} --document-name AWS-StartPortForwardingSessionToRemoteHost --parameters \"host=${aws_lb.this[k].dns_name},portNumber=443,localPortNumber=8444\""
    if !s.public
  }
}

output "app_secret_arns" {
  description = "앱 비밀값 금고 — 값은 런북 8-5 절차로 넣는다"
  value       = { for k, s in aws_secretsmanager_secret.app : k => s.arn }
}
