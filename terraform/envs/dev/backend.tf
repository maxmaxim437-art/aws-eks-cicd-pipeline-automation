# Remote state in the bucket created by terraform/bootstrap.
# Partial configuration: the bucket name is passed at init time, so no account ID
# is hard-coded in Git.
#
#   Local:  terraform init -backend-config="bucket=<TF_STATE_BUCKET>"
#   CI:     the workflow passes vars.TF_STATE_BUCKET
terraform {
  backend "s3" {
    key          = "dev/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true # native S3 locking, no DynamoDB needed
  }
}
