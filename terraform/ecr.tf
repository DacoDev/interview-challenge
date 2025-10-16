resource "aws_ecr_repository" "interview_challenge" {
  name                 = "interview-challenge"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = local.common_tags
}

resource "aws_ecr_lifecycle_policy" "interview_challenge" {
  repository = aws_ecr_repository.interview_challenge.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Keep just the last image"
        selection = {
          tagStatus     = "any"
          countType     = "imageCountMoreThan"
          countNumber   = 2
        }
        action = {
          type = "expire"
        }
      }
    ]
  })
}
