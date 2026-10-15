# Terraform·provider 버전 고정 (플랜 3-0절)
# - Terraform: 작업 PC·팀원·CI 이미지 모두 1.15.8
# - AWS provider: 6.69.x 이상 6.x 미만. 실제 버전은 .terraform.lock.hcl 이 고정하므로 lock 파일도 커밋한다
terraform {
  required_version = "~> 1.15.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.69"
    }
  }
}
