# Terraform Bootstrap – Remote State Bucket

Creates the S3 bucket that stores the Terraform state for the main infrastructure.
Run this **once**, before anything else.

## Why a separate stack?
The main stack keeps its state in S3, but that bucket must exist first.
This small stack creates it and keeps its own (tiny) state locally.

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

# Prints the ready-made backend block for the main stack
terraform output -raw backend_config
```

Change the region / name with variables:
```bash
terraform apply -var="aws_region=eu-central-1" -var="project_name=maxim-gonik"
```

## Cleanup (end of project)
Destroy the main infrastructure first, then empty the bucket (including all
versions) and run `terraform destroy` here.
