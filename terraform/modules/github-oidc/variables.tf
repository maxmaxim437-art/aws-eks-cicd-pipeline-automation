variable "name" {
  description = "Name prefix for the IAM resources"
  type        = string
}

variable "github_repository" {
  description = "GitHub repository allowed to assume the role, in the form owner/repo"
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", var.github_repository))
    error_message = "Use the form owner/repo."
  }
}

variable "github_oidc_sub_prefix" {
  description = "Start of the OIDC 'sub' claim. This repo uses GitHub immutable subjects (owner@id/repo@id). Get it with: gh api repos/<owner>/<repo>/actions/oidc/customization/sub"
  type        = string
}

variable "github_branch" {
  description = "Only workflows running on this branch may assume the role"
  type        = string
  default     = "main"
}

variable "create_oidc_provider" {
  description = "Create the GitHub OIDC provider. Set false if it already exists in the account (only one is allowed per account)."
  type        = bool
  default     = true
}

variable "ecr_repository_arn" {
  description = "ECR repository the workflow may push to"
  type        = string
}

variable "cluster_name" {
  description = "EKS cluster the workflow deploys to"
  type        = string
}

variable "cluster_arn" {
  description = "ARN of the EKS cluster"
  type        = string
}

variable "k8s_namespace" {
  description = "The only Kubernetes namespace the workflow may deploy to"
  type        = string
}
