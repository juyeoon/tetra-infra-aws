provider "aws" {
  region              = var.region
  allowed_account_ids = [var.account_id]

  default_tags {
    tags = {
      Project   = "tetra"
      Env       = var.env
      Owner     = var.owner
      ManagedBy = "terraform"
      Stack     = "monitoring"
    }
  }
}
