data "aws_caller_identity" "current" {}

# ============================================================
# Required outputs (assignment minimum)
# ============================================================
output "eks_cluster_name" {
  description = "[required] EKS cluster name"
  value       = module.eks.cluster_name
}

output "eks_cluster_endpoint" {
  description = "[required] EKS API server endpoint"
  value       = module.eks.cluster_endpoint
}

output "ecr_repository_url" {
  description = "[required] ECR repository URL"
  value       = module.ecr.repository_url
}

output "eks_cluster_role_arn" {
  description = "[required] IAM role ARN of the EKS control plane"
  value       = module.eks.cluster_role_arn
}

output "eks_node_role_arn" {
  description = "[required] IAM role ARN of the worker nodes"
  value       = module.eks.node_role_arn
}

# ============================================================
# Additional useful outputs
# ============================================================
output "aws_account_id" {
  description = "AWS account ID"
  value       = data.aws_caller_identity.current.account_id
}

output "aws_region" {
  description = "AWS region"
  value       = var.aws_region
}

output "eks_cluster_version" {
  description = "Kubernetes version"
  value       = module.eks.cluster_version
}

output "eks_cluster_arn" {
  description = "EKS cluster ARN"
  value       = module.eks.cluster_arn
}

output "eks_node_group_name" {
  description = "Name of the private managed node group"
  value       = module.eks.node_group_name
}

output "eks_cluster_security_group_id" {
  description = "Security group of the cluster and nodes"
  value       = module.eks.cluster_security_group_id
}

output "lb_controller_role_arn" {
  description = "IAM role ARN of the AWS Load Balancer Controller"
  value       = module.eks.lb_controller_role_arn
}

output "ecr_repository_name" {
  description = "ECR repository name"
  value       = module.ecr.repository_name
}

output "vpc_id" {
  description = "VPC ID (needed by the AWS Load Balancer Controller)"
  value       = module.vpc.vpc_id
}

output "public_subnet_ids" {
  description = "Public subnets (load balancer, NAT)"
  value       = module.vpc.public_subnet_ids
}

output "private_subnet_ids" {
  description = "Private subnets (nodes, pods)"
  value       = module.vpc.private_subnet_ids
}

output "availability_zones" {
  description = "Availability zones in use"
  value       = local.azs
}

output "nat_public_ip" {
  description = "Outbound public IP of the private subnets"
  value       = module.vpc.nat_public_ip
}

# ============================================================
# Ready-to-run helper commands
# ============================================================
output "configure_kubectl" {
  description = "Connect kubectl to the cluster"
  value       = "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.eks.cluster_name}"
}

output "ecr_login_command" {
  description = "Log Docker in to ECR"
  value       = "aws ecr get-login-password --region ${var.aws_region} | docker login --username AWS --password-stdin ${split("/", module.ecr.repository_url)[0]}"
}

# ============================================================
# GitHub Actions
# ============================================================
output "github_actions_role_arn" {
  description = "Put this in the GitHub repository variable AWS_ROLE_ARN"
  value       = module.github_oidc.app_deploy_role_arn
}

output "github_repository_variables" {
  description = "Values for GitHub > Settings > Secrets and variables > Actions > Variables"
  value = {
    AWS_REGION       = var.aws_region
    AWS_ROLE_ARN     = module.github_oidc.app_deploy_role_arn
    ECR_REPOSITORY   = module.ecr.repository_name
    EKS_CLUSTER_NAME = module.eks.cluster_name
  }
}
