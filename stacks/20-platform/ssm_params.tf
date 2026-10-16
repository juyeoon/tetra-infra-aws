# 앱 · ArgoCD 가 읽는 값 (Terraform 밖의 도구에 넘기는 다리 — 플랜 3-3 ②)
locals {
  ssm_params = {
    "rds/endpoint" = aws_db_instance.this.address
    "rds/port"     = tostring(aws_db_instance.this.port)
    "rds/db_name"  = var.rds.db_name
    "ecr/registry" = "${var.account_id}.dkr.ecr.${var.region}.amazonaws.com"
  }
}

resource "aws_ssm_parameter" "this" {
  for_each = local.ssm_params

  name  = "/tetra/${var.env}/${each.key}"
  type  = "String"
  value = each.value
}
