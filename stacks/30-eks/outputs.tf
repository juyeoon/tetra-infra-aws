# 뒤 스택(35-web · 40-edge · ops-workflows)과 7단계(infra-k8s 차트 값)가 읽는 값
# cluster_name · cluster_security_group_id · redis_nodegroup_name 은 JYP(ops-workflows)와 약속한 이름 — 바꾸면 인수인계 문서도 같이

output "cluster_name" {
  value = aws_eks_cluster.this.name
}

output "cluster_endpoint" {
  value = aws_eks_cluster.this.endpoint
}

output "cluster_security_group_id" {
  description = "EKS API 443 규칙을 붙일 대상 (Lambda ← 는 ops-workflows)"
  value       = local.cluster_sg_id
}

output "node_security_group_id" {
  value = aws_security_group.node.id
}

output "issuance_alb_security_group_id" {
  description = "발급 ALB 에 붙일 SG — 7단계 Ingress 어노테이션, 40-edge 가 80 ← VPC Origin 규칙 추가"
  value       = aws_security_group.issuance_alb.id
}

output "redis_nodegroup_name" {
  description = "워크플로우가 desired 를 조정할 노드 그룹 (UpdateNodegroupConfig)"
  value       = aws_eks_node_group.this["redis"].node_group_name
}

output "karpenter_queue_name" {
  description = "Karpenter settings.interruptionQueue"
  value       = aws_sqs_queue.karpenter.name
}

output "karpenter_node_role_name" {
  description = "Karpenter EC2NodeClass spec.role"
  value       = aws_iam_role.karpenter_node.name
}

output "pod_role_arns" {
  value = { for k, r in aws_iam_role.pod : k => r.arn }
}
