variable "repository_name" {
  description = "Name of the ECR repository"
  type        = string
}

variable "keep_last_images" {
  description = "How many tagged images to keep (older ones are deleted)"
  type        = number
  default     = 10
}

variable "untagged_expire_days" {
  description = "Delete untagged images after this many days"
  type        = number
  default     = 7
}

variable "force_delete" {
  description = "Allow terraform destroy even when the repository still holds images (true for dev only)"
  type        = bool
  default     = false
}
