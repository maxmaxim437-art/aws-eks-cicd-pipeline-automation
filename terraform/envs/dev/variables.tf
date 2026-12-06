variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Project name, used as a prefix for resource names"
  type        = string
  default     = "maxim-gonik"
}

variable "environment" {
  description = "Environment name"
  type        = string
  default     = "dev"
}

# ------------------------------------------------------------
# Network - small address plan (1,024 addresses in total)
#
#   VPC        10.0.0.0/22
#   public-a   10.0.0.0/26    64 IPs   (load balancer, NAT, public nodes)
#   public-b   10.0.0.64/26   64 IPs
#   (spare)    10.0.0.128/25
#   private-a  10.0.1.0/24   256 IPs   (pods get real VPC IPs -> bigger)
#   private-b  10.0.2.0/24   256 IPs
#   (spare)    10.0.3.0/24
# ------------------------------------------------------------
variable "vpc_cidr" {
  description = "CIDR block of the VPC"
  type        = string
  default     = "10.0.0.0/22"
}

variable "public_subnet_cidrs" {
  description = "Public subnet CIDRs, one per AZ"
  type        = list(string)
  default     = ["10.0.0.0/26", "10.0.0.64/26"]
}

variable "private_subnet_cidrs" {
  description = "Private subnet CIDRs, one per AZ"
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"]
}

# ------------------------------------------------------------
# EKS
# ------------------------------------------------------------
variable "kubernetes_version" {
  description = "Kubernetes version (keep it in EKS standard support)"
  type        = string
  default     = "1.36"
}

variable "endpoint_public_access_cidrs" {
  description = "Who may reach the public Kubernetes API. Narrow to your IP for extra security."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "admin_principal_arns" {
  description = "Extra IAM users/roles with cluster-admin (the creator - the Terraform CI role - is admin automatically). In CI set via GitHub variable EKS_ADMIN_ARNS, e.g. [\"arn:aws:iam::123456789012:user/maxim\"]"
  type        = list(string)
  default     = []
}

variable "node_instance_types" {
  description = "Instance types of the private node group"
  type        = list(string)
  default     = ["t3.medium"]
}

variable "node_capacity_type" {
  description = "ON_DEMAND or SPOT"
  type        = string
  default     = "ON_DEMAND"
}

variable "node_min_size" {
  type    = number
  default = 1
}

variable "node_desired_size" {
  type    = number
  default = 2
}

variable "node_max_size" {
  type    = number
  default = 3
}

# ------------------------------------------------------------
# GitHub Actions (OIDC)
# ------------------------------------------------------------
variable "github_repository" {
  description = "GitHub repository (owner/repo) allowed to deploy"
  type        = string
  default     = "maxmaxim437-art/aws-eks-cicd-pipeline-automation"
}

variable "github_oidc_sub_prefix" {
  description = "Start of the OIDC 'sub' claim. This repo uses GitHub immutable subjects (owner@id/repo@id). Get it with: gh api repos/<owner>/<repo>/actions/oidc/customization/sub"
  type        = string
  default     = "repo:maxmaxim437-art@294527282/aws-eks-cicd-pipeline-automation@1467056042"
}

variable "github_branch" {
  description = "Branch allowed to deploy"
  type        = string
  default     = "main"
}

variable "create_github_oidc_provider" {
  description = "The GitHub OIDC provider is created by terraform/bootstrap, so here it is only looked up"
  type        = bool
  default     = false
}

variable "app_namespace" {
  description = "Kubernetes namespace of the application"
  type        = string
  default     = "maxim-app"
}
