# 기본 서울. CloudFront 리소스는 전역 API 라 이 provider 로 만든다.
# us-east-1 이 필요한 것(WAF CLOUDFRONT 범위 · CloudFront 로그 전송)은 리소스의 region 인자로 지정한다(provider 6).
provider "aws" {
  region              = var.region
  allowed_account_ids = [var.account_id]

  default_tags {
    tags = {
      Project   = "tetra"
      Env       = var.env
      Owner     = var.owner
      ManagedBy = "terraform"
      Stack     = "edge"
    }
  }
}
