# ============================================================
# Kubernetes permissions for the GitHub Actions role
# Admin rights ONLY inside one namespace (not cluster-wide).
# A compromised workflow cannot touch kube-system or other namespaces.
# ============================================================
resource "aws_eks_access_entry" "app_deploy" {
  cluster_name  = var.cluster_name
  principal_arn = aws_iam_role.app_deploy.arn
  type          = "STANDARD"

  # Kubernetes RBAC group - gets ServiceMonitor/PrometheusRule rights in the app
  # namespace only (helm/platform/app-deployer-rbac.yaml)
  kubernetes_groups = ["github-app-deployers"]
}

resource "aws_eks_access_policy_association" "app_deploy" {
  cluster_name  = var.cluster_name
  principal_arn = aws_iam_role.app_deploy.arn
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSAdminPolicy"

  access_scope {
    type       = "namespace"
    namespaces = [var.k8s_namespace]
  }

  depends_on = [aws_eks_access_entry.app_deploy]
}
