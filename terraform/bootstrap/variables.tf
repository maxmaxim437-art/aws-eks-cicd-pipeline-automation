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
