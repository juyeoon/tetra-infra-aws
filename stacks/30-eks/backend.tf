terraform {
  backend "s3" {
    bucket       = "tetra-tfstate-261806339876"
    key          = "tetra/dev/eks.tfstate"
    region       = "ap-northeast-2"
    encrypt      = true
    use_lockfile = true
  }
}
