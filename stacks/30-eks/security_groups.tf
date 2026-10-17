# 보안 그룹 (다이어그램 9쪽 · 플랜 7절). 규칙은 별도 리소스로만 — inline 금지.
# 노드에는 클러스터 SG(EKS 가 만듦 — 컨트롤 플레인 ↔ 노드, 노드끼리)와 노드 SG 를 함께 붙인다(nodegroups.tf).
# Pod 는 노드 ENI 의 SG 를 쓰므로(vpc-cni) "RDS ← 노드 SG" 가 곧 "RDS ← Pod" 다.

resource "aws_security_group" "node" {
  name        = "${local.name}-eks-node"
  description = "EKS nodes and pods"
  vpc_id      = local.vpc_id
  tags = {
    Name                     = "${local.name}-eks-node"
    "karpenter.sh/discovery" = local.cluster_name # Karpenter EC2NodeClass 가 이 태그로 찾는다(7단계)
  }
}

resource "aws_vpc_security_group_egress_rule" "node_all" {
  security_group_id = aws_security_group.node.id
  description       = "All outbound"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_ingress_rule" "node_self" {
  security_group_id            = aws_security_group.node.id
  description                  = "Node to node"
  ip_protocol                  = "-1"
  referenced_security_group_id = aws_security_group.node.id
}

# 발급 ALB — 만드는 것은 LB Controller(7단계, Ingress), SG 는 여기서 미리 만들어 Ingress 어노테이션으로 지정한다.
# "80 ← CloudFront VPC Origin" 규칙은 40-edge 가 이 SG 에 붙인다.
resource "aws_security_group" "issuance_alb" {
  name        = "${local.name}-issuance-alb"
  description = "Issuance ALB (created by LB Controller)"
  vpc_id      = local.vpc_id
  tags        = { Name = "${local.name}-issuance-alb" }
}

resource "aws_vpc_security_group_egress_rule" "issuance_alb_to_pods" {
  security_group_id            = aws_security_group.issuance_alb.id
  description                  = "To issuance API pods"
  ip_protocol                  = "tcp"
  from_port                    = var.app_port
  to_port                      = var.app_port
  referenced_security_group_id = aws_security_group.node.id
}

resource "aws_vpc_security_group_ingress_rule" "node_from_issuance_alb" {
  security_group_id            = aws_security_group.node.id
  description                  = "Issuance API from ALB (target-type ip)"
  ip_protocol                  = "tcp"
  from_port                    = var.app_port
  to_port                      = var.app_port
  referenced_security_group_id = aws_security_group.issuance_alb.id
}

# 관리 포트 8081 — ALB 헬스체크가 요청 처리 포트(8080)와 다른 Tomcat 커넥터로 온다.
# 트래픽이 몰려 8080 스레드가 꽉 차도 헬스체크가 막히지 않게 분리했다 (2026-10-17 B-2)
resource "aws_vpc_security_group_egress_rule" "issuance_alb_to_pods_mgmt" {
  security_group_id            = aws_security_group.issuance_alb.id
  description                  = "Health check to issuance API management port"
  ip_protocol                  = "tcp"
  from_port                    = var.app_management_port
  to_port                      = var.app_management_port
  referenced_security_group_id = aws_security_group.node.id
}

resource "aws_vpc_security_group_ingress_rule" "node_from_issuance_alb_mgmt" {
  security_group_id            = aws_security_group.node.id
  description                  = "Issuance API health check from ALB (management port)"
  ip_protocol                  = "tcp"
  from_port                    = var.app_management_port
  to_port                      = var.app_management_port
  referenced_security_group_id = aws_security_group.issuance_alb.id
}

# EKS API(private 엔드포인트) 443 ← SSM 중계 — 사람의 kubectl 포트 포워딩 · 7단계 ArgoCD 첫 설치
# (Lambda ← 는 ops-workflows 가 붙인다)
resource "aws_vpc_security_group_ingress_rule" "cluster_from_relay" {
  security_group_id            = local.cluster_sg_id
  description                  = "EKS API from SSM relay (kubectl port forwarding)"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  referenced_security_group_id = local.relay_sg_id
}

# 남의 SG 에 붙이는 규칙 (뒤 스택이 만든다 — 플랜 3-4절)
resource "aws_vpc_security_group_ingress_rule" "rds_from_node" {
  security_group_id            = local.rds_sg_id
  description                  = "MySQL from EKS nodes and pods"
  ip_protocol                  = "tcp"
  from_port                    = 3306
  to_port                      = 3306
  referenced_security_group_id = aws_security_group.node.id
}

resource "aws_vpc_security_group_ingress_rule" "gitlab_from_node" {
  security_group_id            = local.gitlab_sg_id
  description                  = "HTTP from EKS nodes (ArgoCD pull)"
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = aws_security_group.node.id
}
