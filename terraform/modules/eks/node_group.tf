# ============================================================
# Launch template - hardening for the worker nodes
# (no image_id -> EKS picks the right optimized AMI automatically)
# ============================================================
resource "aws_launch_template" "node" {
  name_prefix = "${var.cluster_name}-node-"

  # IMDSv2 only (blocks SSRF-style credential theft)
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1 # pods cannot reach node credentials (they use Pod Identity)
  }

  # Encrypted gp3 root disk (gp3 is cheaper and faster than gp2)
  block_device_mappings {
    device_name = "/dev/xvda"

    ebs {
      volume_size           = var.node_disk_size
      volume_type           = "gp3"
      encrypted             = true
      delete_on_termination = true
    }
  }

  tag_specifications {
    resource_type = "instance"
    tags = {
      Name = "${var.cluster_name}-private-node"
    }
  }
}

# ============================================================
# Single managed node group - PRIVATE subnets only
# Design decision: no public nodes. Only the load balancer is public.
# ============================================================
resource "aws_eks_node_group" "private" {
  cluster_name    = aws_eks_cluster.this.name
  node_group_name = "${var.cluster_name}-private"
  node_role_arn   = aws_iam_role.node.arn
  subnet_ids      = var.private_subnet_ids

  ami_type       = "AL2023_x86_64_STANDARD"
  instance_types = var.node_instance_types
  capacity_type  = var.node_capacity_type

  scaling_config {
    min_size     = var.node_min_size
    desired_size = var.node_desired_size
    max_size     = var.node_max_size
  }

  # Rolling updates: replace one node at a time
  update_config {
    max_unavailable = 1
  }

  launch_template {
    id      = aws_launch_template.node.id
    version = aws_launch_template.node.latest_version
  }

  labels = {
    tier = "private"
    role = "app"
  }

  depends_on = [
    aws_iam_role_policy_attachment.node,
    aws_eks_addon.vpc_cni,
    aws_eks_addon.kube_proxy,
    aws_eks_addon.pod_identity_agent,
  ]

  lifecycle {
    # Let an autoscaler change the desired size without Terraform reverting it
    ignore_changes = [scaling_config[0].desired_size]
  }
}
