data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  name         = "${var.project_name}-${var.environment}"
  cluster_name = "${local.name}-eks"

  # First 2 available AZs in the region
  azs = slice(data.aws_availability_zones.available.names, 0, 2)
}

# ============================================================
# Network
# ============================================================
module "vpc" {
  source = "../../modules/vpc"

  name                 = local.name
  vpc_cidr             = var.vpc_cidr
  azs                  = local.azs
  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs
  cluster_name         = local.cluster_name
}

# ============================================================
# EKS cluster + single private node group + IAM
# ============================================================
module "eks" {
  source = "../../modules/eks"

  cluster_name       = local.cluster_name
  kubernetes_version = var.kubernetes_version

  private_subnet_ids = module.vpc.private_subnet_ids

  endpoint_public_access_cidrs = var.endpoint_public_access_cidrs
  admin_principal_arns         = var.admin_principal_arns

  node_instance_types = var.node_instance_types
  node_capacity_type  = var.node_capacity_type
  node_min_size       = var.node_min_size
  node_desired_size   = var.node_desired_size
  node_max_size       = var.node_max_size
}

# ============================================================
# ECR - container registry for the application image
# ============================================================
module "ecr" {
  source = "../../modules/ecr"

  repository_name = "${var.project_name}-app"

  # dev only: lets "terraform destroy" remove the repo even with images inside
  force_delete = true
}

# ============================================================
# GitHub Actions -> AWS with OIDC (no stored AWS keys)
# ============================================================
module "github_oidc" {
  source = "../../modules/github-oidc"

  name                   = local.name
  github_repository      = var.github_repository
  github_oidc_sub_prefix = var.github_oidc_sub_prefix
  github_branch          = var.github_branch
  create_oidc_provider   = var.create_github_oidc_provider

  ecr_repository_arn = module.ecr.repository_arn
  cluster_name       = module.eks.cluster_name
  cluster_arn        = module.eks.cluster_arn
  k8s_namespace      = var.app_namespace
}
