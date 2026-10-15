# 처음 apply 할 때는 버킷이 아직 없으므로 아래 블록을 주석으로 둔다 (state 는 로컬 terraform.tfstate)
#
# 버킷이 생긴 뒤:
#   1) 아래 주석을 푼다
#   2) terraform init -migrate-state   ← "yes" 로 로컬 state 를 버킷으로 복사
#   3) 로컬 terraform.tfstate / terraform.tfstate.backup 삭제 (버킷에 있는 것이 기준)
#
terraform {
  backend "s3" {
    bucket       = "tetra-tfstate-261806339876"
    key          = "tetra/bootstrap.tfstate"
    region       = "ap-northeast-2"
    encrypt      = true
    use_lockfile = true
  }
}
