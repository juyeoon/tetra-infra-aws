# 30-eks 값 (env = dev, 플랜 3-0 · 4-1 · 4-2절 · 런북 6-0). 비밀값 없음 — Git 에 커밋한다
region       = "ap-northeast-2"
account_id   = "261806339876"
env          = "dev"
owner        = "drs"
state_bucket = "tetra-tfstate-261806339876"

cluster_version            = "1.36" # 2026-10-15 결정 — 표준 지원 2027-08-02
cluster_log_types          = ["api", "audit", "authenticator"]
cluster_log_retention_days = 30

# 클러스터 관리자 (2026-10-17 확정) — HJA 는 앱 · 부하 테스트 담당이라 지금은 넣지 않는다
admin_principal_arns = [
  "arn:aws:iam::261806339876:user/sesac11", # drs
  "arn:aws:iam::261806339876:user/JYP",
]

node_groups = {
  # 운영 도구 · Karpenter · KEDA · ArgoCD — AZ a · c 에 1대씩
  system = {
    instance_types = ["m7i.large"]
    min_size       = 2
    desired_size   = 2
    max_size       = 3
    disk_gb        = 50
    labels         = { "tetra.io/pool" = "system" }
    taints         = []
  }
  # 이벤트마다 1대(podAntiAffinity) — 워크플로우가 desired 를 바꾼다. max 3 = 동시 이벤트 상한(2026-10-17, D6)
  redis = {
    instance_types = ["c7i.large", "c6i.large", "m7i.large"] # 재고 부족 대비 대체 2종
    min_size       = 0
    desired_size   = 0
    max_size       = 3
    disk_gb        = 30
    labels         = { "tetra.io/pool" = "redis" }
    taints         = [{ key = "dedicated", value = "redis", effect = "NO_SCHEDULE" }]
  }
}

addon_versions = {
  "vpc-cni"                = "v1.22.4-eksbuild.3"
  "kube-proxy"             = "v1.36.0-eksbuild.48"
  "eks-pod-identity-agent" = "v1.3.10-eksbuild.3"
  "coredns"                = "v1.14.7-eksbuild.11"
  "aws-ebs-csi-driver"     = "v1.67.0-eksbuild.1"
  "metrics-server"         = "v0.9.0-eksbuild.13"
}

app_port            = 8080 # 발급 API (플랜 7절)
app_management_port = 8081 # 발급 API 관리 포트 — 헬스체크 · 지표 (2026-10-17 B-2)

eso_secret_prefixes = [
  "tetra/dev/db/app",  # 발급 API DB 계정
  "tetra/dev/events/", # 이벤트 비밀값 (워크플로우가 씀)
  "tetra/dev/argocd/", # ArgoCD 의 GitLab 읽기 토큰 (7단계)
]
