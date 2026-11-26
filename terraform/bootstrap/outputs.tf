output "state_bucket_name" {
  description = "Name of the S3 bucket that stores the Terraform state"
  value       = aws_s3_bucket.tfstate.bucket
}

output "state_bucket_arn" {
  description = "ARN of the state bucket"
  value       = aws_s3_bucket.tfstate.arn
}

output "aws_region" {
  description = "Region of the state bucket"
  value       = var.aws_region
}

output "backend_init_command" {
  description = "Run this in terraform/envs/dev to connect it to the remote state"
  value       = "terraform init -backend-config=\"bucket=${aws_s3_bucket.tfstate.bucket}\""
}

# ============================================================
# GitHub Actions (Bonus 1)
# ============================================================
output "github_oidc_provider_arn" {
  description = "GitHub OIDC provider (shared by all workflow roles)"
  value       = aws_iam_openid_connect_provider.github.arn
}

output "terraform_plan_role_arn" {
  description = "GitHub variable TF_PLAN_ROLE_ARN"
  value       = aws_iam_role.terraform_plan.arn
}

output "terraform_apply_role_arn" {
  description = "GitHub variable TF_APPLY_ROLE_ARN"
  value       = aws_iam_role.terraform_apply.arn
}

output "github_repository_variables" {
  description = "Values for GitHub > Settings > Secrets and variables > Actions > Variables"
  value = {
    AWS_REGION        = var.aws_region
    TF_STATE_BUCKET   = aws_s3_bucket.tfstate.bucket
    TF_PLAN_ROLE_ARN  = aws_iam_role.terraform_plan.arn
    TF_APPLY_ROLE_ARN = aws_iam_role.terraform_apply.arn
  }
}
