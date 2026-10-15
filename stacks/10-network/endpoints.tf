# VPC 엔드포인트 — private 서브넷이 NAT 를 거치지 않고 AWS 서비스에 닿게 한다 (플랜 3-1절)

# S3 Gateway (무료) — 이미지 레이어 pull · 백업 등. private 라우트 테이블에 경로가 추가된다
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.this.id
  service_name      = "com.amazonaws.${var.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [for rt in aws_route_table.private : rt.id]

  tags = { Name = "${local.name}-vpce-s3" }
}

# Interface 엔드포인트용 SG: 443 ← VPC CIDR (규칙은 별도 리소스로만 — inline 금지)
resource "aws_security_group" "endpoints" {
  name        = "${local.name}-endpoints"
  description = "Interface VPC endpoints - HTTPS from VPC"
  vpc_id      = aws_vpc.this.id

  tags = { Name = "${local.name}-endpoints" }
}

resource "aws_vpc_security_group_ingress_rule" "endpoints_https" {
  security_group_id = aws_security_group.endpoints.id
  description       = "HTTPS from VPC"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = var.vpc_cidr
}

resource "aws_vpc_security_group_egress_rule" "endpoints_all" {
  security_group_id = aws_security_group.endpoints.id
  description       = "All outbound"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# Interface 엔드포인트 8개 — app 서브넷(a·c)에 ENI, private DNS 로 기본 서비스 주소를 그대로 쓴다
resource "aws_vpc_endpoint" "interface" {
  for_each = toset(var.interface_endpoints)

  vpc_id              = aws_vpc.this.id
  service_name        = "com.amazonaws.${var.region}.${each.key}"
  vpc_endpoint_type   = "Interface"
  private_dns_enabled = true
  subnet_ids          = [for k, s in var.subnets : aws_subnet.this[k].id if s.tier == "app"]
  security_group_ids  = [aws_security_group.endpoints.id]

  tags = { Name = "${local.name}-vpce-${replace(each.key, ".", "-")}" }
}
