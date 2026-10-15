# state 는 00-bootstrap 이 만든 버킷에 둔다 (키 규칙: tetra/<env>/<stack>.tfstate)
terraform {
  backend "s3" {
    bucket       = "tetra-tfstate-261806339876"
    key          = "tetra/dev/network.tfstate"
    region       = "ap-northeast-2"
    encrypt      = true
    use_lockfile = true
  }
}
