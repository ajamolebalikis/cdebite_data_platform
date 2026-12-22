provider "aws" {
  region  = var.aws_region
  profile = "personal"

  default_tags {
    tags = {
      Project     = "CDEBite Data Platform"
      Environment = "dev"
      ManagedBy   = "Terraform"
    }
  }
}

resource "aws_s3_bucket" "raw_landing" {
  bucket        = var.raw_bucket_name
  force_destroy = false

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_public_access_block" "raw_landing" {
  bucket = aws_s3_bucket.raw_landing.id

  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "raw_landing" {
  bucket = aws_s3_bucket.raw_landing.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_versioning" "raw_landing" {
  bucket = aws_s3_bucket.raw_landing.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "raw_landing" {
  bucket = aws_s3_bucket.raw_landing.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}
