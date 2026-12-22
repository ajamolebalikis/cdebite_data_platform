terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0, < 7.0"
    }
  }

  backend "s3"  {
  bucket       = "cdebite-unified-bucket"
  key          = "terraform/state/cdebite-data-platform/dev/terraform.tfstate"
  region       = "eu-central-1"
  encrypt      = true
  use_lockfile = true
  profile      = "default"
}
}
