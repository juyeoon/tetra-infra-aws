# 보안 그룹 (다이어그램 9쪽). 규칙은 별도 리소스로만 — inline 금지
# EKS 노드(ArgoCD) · Lambda → GitLab 80 규칙은 그 SG 가 생기는 20-platform 에서 이 SG 에 추가한다

resource "aws_security_group" "this" {
  for_each = {
    gitlab-ec2 = "GitLab server" # 설명을 바꾸면 SG 가 교체된다 — 그대로 둔다
    runner     = "GitLab runners - outbound only"
    # 빌드 Runner(privileged DinD)는 따로 — runner SG 에 붙는 규칙(RDS 3306 ← runner 등)이 이 호스트에는 닿지 않게 (2026-10-19)
    runner-build = "GitLab build runner (privileged DinD) - outbound only"
    ssm-relay    = "SSM port-forwarding relay - outbound only"
  }

  name        = "${local.name}-${each.key}"
  description = each.value
  vpc_id      = local.vpc_id
  tags        = { Name = "${local.name}-${each.key}" }
}

# 모두 아웃바운드 전체 허용 (패키지·이미지 받기는 NAT, AWS 호출은 엔드포인트)
resource "aws_vpc_security_group_egress_rule" "all" {
  for_each          = aws_security_group.this
  security_group_id = each.value.id
  description       = "All outbound"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# GitLab 80 ← SSM 중계(사람의 포트 포워딩) · Runner · 빌드 Runner — SSH 없음, TLS 없음(C안)
resource "aws_vpc_security_group_ingress_rule" "gitlab_from" {
  for_each = {
    ssm-relay    = aws_security_group.this["ssm-relay"].id
    runner       = aws_security_group.this["runner"].id
    runner-build = aws_security_group.this["runner-build"].id
  }

  security_group_id            = aws_security_group.this["gitlab-ec2"].id
  description                  = "HTTP from ${each.key}"
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = each.value
}
