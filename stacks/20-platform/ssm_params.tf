# 앱 · ArgoCD 가 읽는 값 (Terraform 밖의 도구에 넘기는 다리 — 플랜 3-3 ②)
locals {
  ssm_params = {
    "rds/endpoint" = aws_db_instance.this.address
    "rds/port"     = tostring(aws_db_instance.this.port)
    # 앱이 접속하는 공용 스키마. 테넌트 데이터는 t_{tenant_id} 스키마(Console이 WF5에서 Flyway로 생성).
    # var.rds.db_name("tetra")은 RDS를 만들 때 생긴 빈 DB — 바꾸면 RDS가 교체되므로 그대로 둔다
    "rds/db_name"  = "tetra_platform"
    "ecr/registry" = "${var.account_id}.dkr.ecr.${var.region}.amazonaws.com"
  }
}

resource "aws_ssm_parameter" "this" {
  for_each = local.ssm_params

  name  = "/tetra/${var.env}/${each.key}"
  type  = "String"
  value = each.value
}
