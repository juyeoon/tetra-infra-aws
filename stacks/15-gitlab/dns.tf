# GitLab 진입 (2026-10-15 C안): ALB · ACM 없이 GitLab EC2 가 HTTP 80 으로 직접 받는다
# - 사람: SSM 포트 포워딩(터널 자체가 암호화) + PC hosts → http://gitlab.tetra
# - 기계(Runner · ArgoCD · Lambda): VPC 안에서 http://gitlab.tetra (다른 내부 통신과 같이 HTTP)
# 이름은 공개 도메인(tetraops.cloud, 발급 서비스 전용)과 무관한 내부 전용 이름 gitlab.tetra (2026-10-15)

resource "aws_route53_zone" "gitlab_private" {
  name    = local.gitlab_fqdn
  comment = "GitLab inside VPC only"

  vpc {
    vpc_id = local.vpc_id
  }
}

# 복구로 인스턴스가 바뀌면 IP 도 바뀌므로 apply 한 번이면 따라간다
resource "aws_route53_record" "gitlab_private" {
  zone_id = aws_route53_zone.gitlab_private.zone_id
  name    = local.gitlab_fqdn
  type    = "A"
  ttl     = 60
  records = [aws_instance.this["gitlab"].private_ip]
}
