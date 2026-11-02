provider "aws" {
  region              = var.region
  allowed_account_ids = [var.account_id]

  default_tags {
    tags = {
      Project   = "tetra"
      Env       = var.env
      Owner     = var.owner
      ManagedBy = "terraform"
      Stack     = "platform"
    }
  }
}

# us-east-1 — CloudFront 함수 지표가 이 리전에만 있어, 그 경보(40-edge)가 보낼 Slack 토픽을 여기 만든다 (sns.tf, 2026-11-02)
provider "aws" {
  alias               = "use1"
  region              = "us-east-1"
  allowed_account_ids = [var.account_id]

  default_tags {
    tags = {
      Project   = "tetra"
      Env       = var.env
      Owner     = var.owner
      ManagedBy = "terraform"
      Stack     = "platform"
    }
  }
}
