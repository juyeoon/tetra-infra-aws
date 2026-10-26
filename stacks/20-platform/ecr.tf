# ECR — 이미지 3 · 외부 이미지 미러 1 · Helm 차트(OCI) 2. 계정에 한 벌, 같은 SHA 이미지를 그대로 승격한다 (컨벤션 8절)
resource "aws_ecr_repository" "this" {
  for_each = toset(var.ecr_repositories)

  name                 = "tetra/${each.key}"
  image_tag_mutability = "IMMUTABLE" # 같은 태그로 덮어쓰기 금지 (태그 = 커밋 SHA · 차트 버전)

  image_scanning_configuration {
    scan_on_push = true
  }

  lifecycle {
    prevent_destroy = true
  }
}

# 태그 없는 이미지(빌드 중간 산물)만 7일 뒤 정리
resource "aws_ecr_lifecycle_policy" "this" {
  for_each   = aws_ecr_repository.this
  repository = each.value.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "expire untagged after 7 days"
      selection = {
        tagStatus   = "untagged"
        countType   = "sinceImagePushed"
        countUnit   = "days"
        countNumber = 7
      }
      action = { type = "expire" }
    }]
  })
}
