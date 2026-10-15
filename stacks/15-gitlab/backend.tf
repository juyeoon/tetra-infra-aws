# GitLab 은 20-platform 과 state 를 나눈다 — platform 변경이 GitLab 을 건드리지 못하게 (플랜 3-3절)
# GitLab 리소스는 CI 가 아니라 작업 PC(SSM)에서만 바꾼다 — 실행 중인 파이프라인이 자기 GitLab 을 바꾸면 끊긴다
terraform {
  backend "s3" {
    bucket       = "tetra-tfstate-261806339876"
    key          = "tetra/dev/gitlab.tfstate"
    region       = "ap-northeast-2"
    encrypt      = true
    use_lockfile = true
  }
}
