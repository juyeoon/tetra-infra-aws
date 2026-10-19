# ---------- S3 오리진 접근 (테넌트 버킷은 WF5 가 만들고, 버킷 정책에 이 배포의 OAC 를 허용한다) ----------
resource "aws_cloudfront_origin_access_control" "s3" {
  name                              = "${local.name}-tenant-s3"
  description                       = "멀티테넌트 배포 → 테넌트 콘텐츠 버킷 tetra-storage-${var.env}-<tenant_id> (SigV4)"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# ---------- VPC Origin → 발급 ALB (internal, HTTP 80 — 플랜 4-5) ----------
resource "aws_cloudfront_vpc_origin" "issuance" {
  vpc_origin_endpoint_config {
    name                   = "${local.name}-vpco"
    arn                    = data.aws_lb.issuance.arn
    http_port              = 80
    https_port             = 443
    origin_protocol_policy = "http-only"
    origin_ssl_protocols {
      items    = ["TLSv1.2"]
      quantity = 1
    }
  }

  timeouts {
    create = "30m"
    update = "30m"
    delete = "30m"
  }
}

# VPC Origin 을 처음 만들면 CloudFront 가 VPC 에 관리형 SG 를 만든다 → 그 SG 에서 오는 80 을 발급 ALB 가 받는다
# (A7 발견 ②: 이 규칙 전에는 VPC 안에서도 ALB 로 요청이 안 간다)
data "aws_security_group" "vpc_origin" {
  vpc_id = local.vpc_id
  name   = "CloudFront-VPCOrigins-Service-SG"

  depends_on = [aws_cloudfront_vpc_origin.issuance]
}

resource "aws_vpc_security_group_ingress_rule" "alb_from_vpc_origin" {
  security_group_id            = local.alb_sg_id
  description                  = "HTTP from CloudFront VPC Origin"
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = data.aws_security_group.vpc_origin.id
}
