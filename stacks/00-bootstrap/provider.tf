provider "aws" {
  region = var.region

  # 다른 계정 자격 증명으로 실수로 apply 하는 것을 막는다
  allowed_account_ids = [var.account_id]

  # 모든 리소스에 붙는 태그 (값은 소문자, 플랜 3-0절)
  default_tags {
    tags = {
      Project   = "tetra"
      Env       = var.env
      Owner     = var.owner
      ManagedBy = "terraform"
      Stack     = "bootstrap"
    }
  }
}
