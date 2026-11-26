output "app_deploy_role_arn" {
  description = "IAM role ARN for the app build & deploy workflow (GitHub variable AWS_ROLE_ARN)"
  value       = aws_iam_role.app_deploy.arn
}

output "oidc_provider_arn" {
  description = "ARN of the GitHub OIDC provider"
  value       = local.oidc_provider_arn
}
