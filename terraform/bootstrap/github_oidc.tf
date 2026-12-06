# ============================================================
# GitHub OIDC provider + IAM roles for the Terraform workflow (Bonus 1)
#
# Lives in bootstrap to solve the chicken-and-egg problem:
# the workflow needs these roles to run Terraform, so they must exist first.
# ============================================================
locals {
  github_oidc_host = "token.actions.githubusercontent.com"
  repo             = var.github_repository
  sub_prefix       = var.github_oidc_sub_prefix # e.g. repo:owner@123/repo@456
}

data "tls_certificate" "github" {
  url = "https://${local.github_oidc_host}"
}

# One per AWS account - shared by every GitHub workflow role
resource "aws_iam_openid_connect_provider" "github" {
  url             = "https://${local.github_oidc_host}"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = [data.tls_certificate.github.certificates[0].sha1_fingerprint]
}

# ------------------------------------------------------------
# Access to the state bucket (both roles need it, incl. the lock file)
# ------------------------------------------------------------
data "aws_iam_policy_document" "state_access" {
  statement {
    sid       = "ListStateBucket"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.tfstate.arn]
  }

  statement {
    sid       = "ReadWriteStateAndLock"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.tfstate.arn}/${var.state_key_prefix}*"]
  }
}

# ============================================================
# Role 1: terraform-plan  (READ-ONLY)
# Pull requests and pushes to main. A malicious PR cannot change anything.
# ============================================================
data "aws_iam_policy_document" "plan_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.github_oidc_host}:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.github_oidc_host}:sub"
      values = [
        "${local.sub_prefix}:pull_request",
        "${local.sub_prefix}:ref:refs/heads/${var.github_branch}",
      ]
    }
  }
}

resource "aws_iam_role" "terraform_plan" {
  name                 = "${var.project_name}-github-terraform-plan"
  description          = "GitHub Actions: terraform plan (read-only) for ${local.repo}"
  assume_role_policy   = data.aws_iam_policy_document.plan_trust.json
  max_session_duration = 3600
}

resource "aws_iam_role_policy_attachment" "plan_readonly" {
  role       = aws_iam_role.terraform_plan.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

resource "aws_iam_role_policy" "plan_state" {
  name   = "terraform-state"
  role   = aws_iam_role.terraform_plan.id
  policy = data.aws_iam_policy_document.state_access.json
}

# ============================================================
# Role 2: terraform-apply  (FULL ACCESS)
# Only jobs running in the protected GitHub Environment (manual approval).
# ============================================================
data "aws_iam_policy_document" "apply_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.github_oidc_host}:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.github_oidc_host}:sub"
      values   = ["${local.sub_prefix}:environment:${var.github_environment}"]
    }
  }
}

resource "aws_iam_role" "terraform_apply" {
  name                 = "${var.project_name}-github-terraform-apply"
  description          = "GitHub Actions: terraform apply/destroy for ${local.repo} (environment ${var.github_environment})"
  assume_role_policy   = data.aws_iam_policy_document.apply_trust.json
  max_session_duration = 3600
}

# Terraform creates VPC, EKS, IAM roles, KMS keys... -> needs broad rights.
# Protected by: OIDC (no keys) + environment-only trust + required reviewers.
resource "aws_iam_role_policy_attachment" "apply_admin" {
  role       = aws_iam_role.terraform_apply.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}
