
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = "ap-south-1"
}

# S3 bucket to store Terraform remote state.
# helps share the (state file) with the team instead of keeping it only locally.
resource "aws_s3_bucket" "terraform_state" {
  bucket = "alb-asg-terraform-state09-12-2026"

 
 # lifecycle {
 #   prevent_destroy = true   # Prevents Terraform from accidentally deleting the state bucket.
 #  }

  tags = {
    Name = "Terraform Remote State"
  }
}

# Enabling versioning to keep previous versions of the state file.
#
# This helps recover the state if it is accidentally modified or deleted.
resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.terraform_state.id

  versioning_configuration {
    status = "Enabled"
  }
}

# Enabling server-side encryption to protect the state file stored in S3.
resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.terraform_state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Blocking public access so the Terraform state file cannot be exposed publicly.
resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.terraform_state.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}
