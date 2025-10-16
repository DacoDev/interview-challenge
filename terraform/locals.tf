locals {
  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
    Repository  = "https://github.com/DacoDev/interview-challenge"
  }

  cluster_name = "${var.project_name}-${var.environment}-eks"
}
