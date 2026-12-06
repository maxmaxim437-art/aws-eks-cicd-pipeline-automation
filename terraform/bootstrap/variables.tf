variable "aws_region" {
  description = "AWS region for the state bucket"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Project name, used as a prefix for resource names"
  type        = string
  default     = "maxim-gonik"
}

variable "noncurrent_version_days" {
  description = "Days to keep old versions of the state file before deleting them"
  type        = number
  default     = 90
}

# ------------------------------------------------------------
# GitHub Actions (Bonus 1 - Terraform CI/CD)
# ------------------------------------------------------------
variable "github_repository" {
  description = "GitHub repository (owner/repo) that runs the Terraform workflow"
  type        = string
  default     = "maxmaxim437-art/aws-eks-cicd-pipeline-automation"
}

variable "github_oidc_sub_prefix" {
  description = "Start of the OIDC 'sub' claim. This repo uses GitHub immutable subjects (owner@id/repo@id). Get it with: gh api repos/<owner>/<repo>/actions/oidc/customization/sub"
  type        = string
  default     = "repo:maxmaxim437-art@294527282/aws-eks-cicd-pipeline-automation@1467056042"
}

variable "github_branch" {
  description = "Branch whose pushes may run terraform plan"
  type        = string
  default     = "main"
}

variable "github_environment" {
  description = "GitHub Environment (with required reviewers) that may run terraform apply/destroy"
  type        = string
  default     = "dev"
}

variable "state_key_prefix" {
  description = "Prefix (folder) of the state files inside the bucket"
  type        = string
  default     = "dev/"
}
