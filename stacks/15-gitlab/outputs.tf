output "gitlab_url" {
  description = "VPC 안(Runner · ArgoCD · Lambda)에서 쓰는 주소"
  value       = "http://${local.gitlab_fqdn}"
}

output "gitlab_private_ip" {
  value = aws_instance.this["gitlab"].private_ip
}

output "instance_ids" {
  value = { for k, i in aws_instance.this : k => i.id }
}

output "security_group_ids" {
  description = "20-platform 이 규칙을 추가할 때 참조 (예: gitlab-ec2 80 ← EKS 노드 · Lambda, RDS 3306 ← ssm-relay)"
  value       = { for k, sg in aws_security_group.this : k => sg.id }
}

output "gitlab_bucket" {
  value = aws_s3_bucket.gitlab.bucket
}

output "operator_policy_arn" {
  value = aws_iam_policy.operator.arn
}

output "port_forward_command" {
  description = "PowerShell 에서 GitLab 접속용 포트 포워딩 — hosts 에 127.0.0.1 gitlab.tetra 추가 후 http://gitlab.tetra (PC 의 80 이 사용 중이면 localPortNumber=8080 으로 바꾸고 :8080)"
  value       = "aws ssm start-session --target ${aws_instance.this["ssm-relay"].id} --document-name AWS-StartPortForwardingSessionToRemoteHost --parameters host=${aws_instance.this["gitlab"].private_ip},portNumber=80,localPortNumber=80"
}
