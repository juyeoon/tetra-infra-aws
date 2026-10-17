locals {
  name = "tetra-${var.env}"

  # 라우팅 기준: public → IGW, db → VPC 안만, 나머지(private) → 같은 AZ 의 NAT
  private_tiers = ["app", "portal", "console", "tools"]

  # app 서브넷: LBC 가 발급용 internal ALB 를 만들 때, Karpenter 가 app 노드를 띄울 때 이 태그로 서브넷을 찾는다 (플랜 3-1절 · D15)
  app_tags = {
    "kubernetes.io/role/internal-elb"           = "1"
    "kubernetes.io/cluster/${var.cluster_name}" = "shared"
    "karpenter.sh/discovery"                    = var.cluster_name
  }
}

# ---------- VPC ----------
resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true # Interface 엔드포인트 private DNS 에 필요

  tags = { Name = "${local.name}-vpc" }

  lifecycle {
    prevent_destroy = true
  }
}

# 기본 SG 는 규칙을 모두 비워 둔다 — 실수로 기본 SG 에 붙은 리소스가 통신하지 않게
resource "aws_default_security_group" "this" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${local.name}-default-unused" }
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${local.name}-igw" }
}

# ---------- 서브넷 12개 ----------
resource "aws_subnet" "this" {
  for_each = var.subnets

  vpc_id                  = aws_vpc.this.id
  cidr_block              = each.value.cidr
  availability_zone       = var.azs[each.value.az]
  map_public_ip_on_launch = false # public 서브넷에도 인스턴스를 두지 않는다 (NAT · ALB 만)

  tags = merge(
    { Name = "${local.name}-${each.key}", Tier = each.value.tier },
    each.value.tier == "app" ? local.app_tags : {},
  )

  lifecycle {
    prevent_destroy = true
  }
}

# ---------- NAT (AZ 마다 1개, public 서브넷) ----------
resource "aws_eip" "nat" {
  for_each = var.azs

  domain = "vpc"
  tags   = { Name = "${local.name}-nat-${each.key}" }
}

resource "aws_nat_gateway" "this" {
  for_each = var.azs

  allocation_id = aws_eip.nat[each.key].id
  subnet_id     = aws_subnet.this["public-${each.key}"].id
  tags          = { Name = "${local.name}-nat-${each.key}" }

  depends_on = [aws_internet_gateway.this]
}

# ---------- 라우트 테이블 ----------
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${local.name}-rt-public" }
}

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.this.id
}

resource "aws_route_table" "private" {
  for_each = var.azs

  vpc_id = aws_vpc.this.id
  tags   = { Name = "${local.name}-rt-private-${each.key}" }
}

resource "aws_route" "private_nat" {
  for_each = var.azs

  route_table_id         = aws_route_table.private[each.key].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.this[each.key].id
}

# db 서브넷은 VPC 안(local 경로)만 — 밖으로 나가는 경로가 없다
resource "aws_route_table" "db" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${local.name}-rt-db" }
}

resource "aws_route_table_association" "this" {
  for_each = var.subnets

  subnet_id = aws_subnet.this[each.key].id
  route_table_id = (
    each.value.tier == "public" ? aws_route_table.public.id :
    each.value.tier == "db" ? aws_route_table.db.id :
    aws_route_table.private[each.value.az].id
  )
}
