# 10-network 값 (env = dev, 플랜 3-1절, 다이어그램 3·7쪽). 비밀값 없음 — Git 에 커밋한다.
# 파일 이름이 terraform.tfvars 라서 terraform plan / apply 가 자동으로 읽는다 (-var-file 불필요)
region       = "ap-northeast-2"
account_id   = "261806339876"
env          = "dev"
owner        = "drs"
cluster_name = "tetra-dev"

vpc_cidr = "10.20.0.0/16"

azs = {
  a = "ap-northeast-2a"
  c = "ap-northeast-2c"
}

subnets = {
  public-a  = { cidr = "10.20.0.0/24", az = "a", tier = "public" }
  public-c  = { cidr = "10.20.1.0/24", az = "c", tier = "public" }
  app-a     = { cidr = "10.20.16.0/20", az = "a", tier = "app" }
  app-c     = { cidr = "10.20.32.0/20", az = "c", tier = "app" }
  db-a      = { cidr = "10.20.48.0/24", az = "a", tier = "db" }
  db-c      = { cidr = "10.20.49.0/24", az = "c", tier = "db" }
  tools-a   = { cidr = "10.20.64.0/24", az = "a", tier = "tools" }
  tools-c   = { cidr = "10.20.65.0/24", az = "c", tier = "tools" }
  portal-a  = { cidr = "10.20.80.0/24", az = "a", tier = "portal" }
  portal-c  = { cidr = "10.20.81.0/24", az = "c", tier = "portal" }
  console-a = { cidr = "10.20.82.0/24", az = "a", tier = "console" }
  console-c = { cidr = "10.20.83.0/24", az = "c", tier = "console" }
}

interface_endpoints = [
  "ecr.api",
  "ecr.dkr",
  "sts",
  "logs",
  "ssm",
  "ssmmessages",
  "ec2messages",
  "eks-auth",
]

flow_log_retention_days = 30
