terraform {
  required_version = ">= 1.10.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0, < 7.0"
    }
  }
  # Supply bucket, key, region and profile at init time.
  backend "s3" {
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region  = var.region
  profile = var.profile
}

variable "region" {
  type    = string
  default = "eu-central-1"
}
variable "profile" {
  type        = string
  description = "AWS CLI profile of your personal account"
}
variable "raw_bucket" {
  type = string
}
variable "my_ip_cidr" {
  type        = string
  description = "Your public IP followed by /32"
}
variable "admin_password" {
  type      = string
  sensitive = true
}

data "aws_vpc" "default" {
  default = true
}
data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

resource "aws_iam_role" "redshift" {
  name = "cdebite-redshift-s3-read"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "redshift.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "read_raw" {
  role = aws_iam_role.redshift.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = "s3:ListBucket", Resource = "arn:aws:s3:::${var.raw_bucket}" },
      { Effect = "Allow", Action = "s3:GetObject", Resource = "arn:aws:s3:::${var.raw_bucket}/*" }
    ]
  })
}

resource "aws_security_group" "redshift" {
  name   = "cdebite-redshift"
  vpc_id = data.aws_vpc.default.id
  ingress {
    from_port   = 5439
    to_port     = 5439
    protocol    = "tcp"
    cidr_blocks = [var.my_ip_cidr]
  }
}

resource "aws_redshiftserverless_namespace" "this" {
  namespace_name       = "cdebite"
  db_name              = "cdebite"
  admin_username       = "cdebite_admin"
  admin_user_password  = var.admin_password
  iam_roles            = [aws_iam_role.redshift.arn]
  default_iam_role_arn = aws_iam_role.redshift.arn
}

resource "aws_redshiftserverless_workgroup" "this" {
  workgroup_name      = "cdebite"
  namespace_name      = aws_redshiftserverless_namespace.this.namespace_name
  base_capacity       = 4
  max_capacity        = 8
  publicly_accessible = true
  subnet_ids          = data.aws_subnets.default.ids
  security_group_ids  = [aws_security_group.redshift.id]
}

# Stops queries after 8 RPU-hours in a day.
resource "aws_redshiftserverless_usage_limit" "daily" {
  resource_arn  = aws_redshiftserverless_workgroup.this.arn
  usage_type    = "serverless-compute"
  period        = "daily"
  amount        = 8
  breach_action = "deactivate"
}

output "redshift_host" {
  value = aws_redshiftserverless_workgroup.this.endpoint[0].address
}
output "redshift_role_arn" {
  value = aws_iam_role.redshift.arn
}
