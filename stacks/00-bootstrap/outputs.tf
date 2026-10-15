output "state_bucket" {
  description = "다른 스택 backend 의 bucket 값"
  value       = aws_s3_bucket.tfstate.bucket
}

output "state_bucket_arn" {
  description = "CI 역할(ci-terraform-plan/apply) 권한에 쓸 ARN"
  value       = aws_s3_bucket.tfstate.arn
}
