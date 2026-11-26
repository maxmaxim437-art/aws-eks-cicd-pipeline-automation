# Terraform Bootstrap

Run this **once**, from your computer, before anything else. It creates:

1. The S3 bucket that stores the Terraform state
2. The GitHub OIDC provider (one per AWS account)
3. Two IAM roles for the Terraform workflow (Bonus 1):
   - `terraform-plan` – read-only, for pull requests and `main`
   - `terraform-apply` – admin, **only** for jobs in the protected GitHub Environment `dev`

## Why a separate stack?
Chicken-and-egg: the main stack keeps its state in this bucket, and the Terraform
workflow needs these roles to run at all – so they must exist first.
This small stack creates them and keeps its own (tiny) state locally.

## What it creates
| Resource | Purpose |
|---|---|
| S3 bucket `<project>-tfstate-<account-id>` | Stores the state file |
| Versioning | Roll back a broken/corrupted state |
| SSE-S3 encryption | State is encrypted at rest |
| Public access block + ACLs disabled | Bucket can never become public |
| Bucket policy (TLS only) | Denies non-HTTPS access |
| Lifecycle rule | Deletes old state versions after 90 days (cost) |

**Locking:** no DynamoDB table is needed. Terraform >= 1.10 supports native
S3 locking with `use_lockfile = true` (a `.tflock` object in the bucket).

## Usage
```bash
cd terraform/bootstrap
terraform init
terraform plan
terraform apply

# Values for the GitHub repository variables
terraform output github_repository_variables

# Command to connect terraform/envs/dev to the state bucket
terraform output -raw backend_init_command
```

Change the region / name with variables:
```bash
terraform apply -var="aws_region=eu-central-1" -var="project_name=maxim-gonik"
```

## Cleanup (end of project)
Destroy the main infrastructure first, then empty the bucket (including all
versions) and run `terraform destroy` here.
