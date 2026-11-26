output "repository_url" {
  description = "Full URL of the repository (used for docker push / Helm image)"
  value       = aws_ecr_repository.this.repository_url
}

output "repository_arn" {
  description = "ARN of the repository"
  value       = aws_ecr_repository.this.arn
}

output "repository_name" {
  description = "Name of the repository"
  value       = aws_ecr_repository.this.name
}

output "registry_id" {
  description = "Registry ID (the AWS account ID)"
  value       = aws_ecr_repository.this.registry_id
}
