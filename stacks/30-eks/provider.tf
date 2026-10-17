# AWS 리소스만 만든다. 클러스터 안(ArgoCD · 애드온 차트)은 이 스택이 건드리지 않는다 —
# helm/kubernetes provider 를 쓰면 MR 의 plan(일반 Runner)이 클러스터에 접속해야 하고,
# 그러려면 리뷰 전 코드가 도는 일반 Runner 에 클러스터 Secret 읽기 권한을 줘야 해서 쓰지 않는다 (런북 6단계).
provider "aws" {
  region              = var.region
  allowed_account_ids = [var.account_id]

  default_tags {
    tags = {
      Project   = "tetra"
      Env       = var.env
      Owner     = var.owner
      ManagedBy = "terraform"
      Stack     = "eks"
    }
  }
}
