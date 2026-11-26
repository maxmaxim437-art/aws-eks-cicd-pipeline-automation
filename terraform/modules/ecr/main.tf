resource "aws_ecr_repository" "this" {
  name = var.repository_name

  # A tag can never be overwritten -> every deployment is traceable to one image
  image_tag_mutability = "IMMUTABLE"

  # Free basic vulnerability scan on every push
  image_scanning_configuration {
    scan_on_push = true
  }

  # Encryption at rest (AES256 - no extra KMS cost)
  encryption_configuration {
    encryption_type = "AES256"
  }

  force_delete = var.force_delete
}

# Cost: keep storage small by cleaning old images automatically
resource "aws_ecr_lifecycle_policy" "this" {
  repository = aws_ecr_repository.this.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Delete untagged images after ${var.untagged_expire_days} days"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = var.untagged_expire_days
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 2
        description  = "Keep only the last ${var.keep_last_images} images"
        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = var.keep_last_images
        }
        action = { type = "expire" }
      }
    ]
  })
}
