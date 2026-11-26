output "vpc_id" {
  description = "ID of the VPC"
  value       = module.vpc.vpc_id
}

output "public_subnet_ids" {
  description = "IDs of the public subnets"
  value       = module.vpc.public_subnet_ids
}

output "private_subnet_ids" {
  description = "IDs of the private subnets"
  value       = module.vpc.private_subnet_ids
}

output "nat_public_ip" {
  description = "Outbound public IP of the private subnets"
  value       = module.vpc.nat_public_ip
}

output "availability_zones" {
  description = "Availability zones in use"
  value       = local.azs
}

# ------------------------------------------------------------
# EKS
# ------------------------------------------------------------
output "eks_cluster_name" {
  description = "EKS cluster name"
  value       = module.eks.cluster_name
}

output "eks_cluster_endpoint" {
  description = "EKS API server endpoint"
  value       = module.eks.cluster_endpoint
}

output "eks_cluster_version" {
  description = "Kubernetes version"
  value       = module.eks.cluster_version
}

output "eks_cluster_role_arn" {
  description = "IAM role ARN of the EKS control plane"
  value       = module.eks.cluster_role_arn
}

output "eks_node_role_arn" {
  description = "IAM role ARN of the worker nodes"
  value       = module.eks.node_role_arn
}

output "lb_controller_role_arn" {
  description = "IAM role ARN of the AWS Load Balancer Controller"
  value       = module.eks.lb_controller_role_arn
}

output "configure_kubectl" {
  description = "Run this to connect kubectl to the cluster"
  value       = "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.eks.cluster_name}"
}
