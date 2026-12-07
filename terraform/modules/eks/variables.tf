variable "cluster_name" {
  description = "Name of the EKS cluster"
  type        = string
}

variable "kubernetes_version" {
  description = "Kubernetes version of the cluster"
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnets for the control plane ENIs and the node group"
  type        = list(string)
}

variable "endpoint_public_access_cidrs" {
  description = "CIDRs allowed to reach the public Kubernetes API endpoint"
  type        = list(string)
}

variable "admin_principal_arns" {
  description = "Extra IAM principals (users/roles) that get cluster-admin access"
  type        = list(string)
  default     = []
}

variable "log_retention_days" {
  description = "Retention of the control plane logs in CloudWatch"
  type        = number
  default     = 14
}

# ---------------- Node group ----------------
variable "node_instance_types" {
  description = "EC2 instance types for the node group"
  type        = list(string)
}

variable "node_capacity_type" {
  description = "ON_DEMAND or SPOT"
  type        = string
  default     = "ON_DEMAND"
}

variable "node_min_size" {
  type = number
}

variable "node_desired_size" {
  type = number
}

variable "node_max_size" {
  type = number
}

variable "node_disk_size" {
  description = "Root volume size (GiB) of each node"
  type        = number
  default     = 20
}
