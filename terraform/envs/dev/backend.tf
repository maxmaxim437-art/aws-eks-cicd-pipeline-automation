# Remote state in the bucket created by terraform/bootstrap.
# Replace <ACCOUNT_ID> with your AWS account ID
# (or paste the block printed by: terraform -chdir=../../bootstrap output -raw backend_config)
terraform {
  backend "s3" {
    bucket       = "maxim-gonik-tfstate-<ACCOUNT_ID>"
    key          = "dev/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true # native S3 locking, no DynamoDB needed
  }
}
