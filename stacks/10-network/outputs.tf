# 20-platform 이 terraform_remote_state 로 읽는 값

output "vpc_id" {
  value = aws_vpc.this.id
}

output "vpc_cidr" {
  value = aws_vpc.this.cidr_block
}

output "azs" {
  description = "AZ 별칭 → 실제 AZ 이름"
  value       = var.azs
}

output "subnet_ids" {
  description = "서브넷 이름(<용도>-<az>) → ID"
  value       = { for k, s in aws_subnet.this : k => s.id }
}

output "subnet_ids_by_tier" {
  description = "용도 → 서브넷 ID 목록 (a, c 순서)"
  value = {
    for tier in distinct([for s in values(var.subnets) : s.tier]) :
    tier => [for k in sort(keys(var.subnets)) : aws_subnet.this[k].id if var.subnets[k].tier == tier]
  }
}

output "route_table_ids" {
  value = {
    public    = aws_route_table.public.id
    private_a = aws_route_table.private["a"].id
    private_c = aws_route_table.private["c"].id
    db        = aws_route_table.db.id
  }
}

output "endpoint_sg_id" {
  value = aws_security_group.endpoints.id
}

output "nat_public_ips" {
  description = "NAT 의 공인 IP — 외부 서비스에 허용 IP 로 등록할 때"
  value       = { for k, e in aws_eip.nat : k => e.public_ip }
}

output "cluster_name" {
  description = "app 서브넷 태그에 쓴 클러스터 이름 — 20-platform 이 같은 값을 쓰는지 확인용"
  value       = var.cluster_name
}
