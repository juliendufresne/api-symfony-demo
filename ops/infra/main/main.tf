terraform {
  backend "s3" {}

  required_version = ">= 1.5"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.40"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

module "networking" {
  source = "../modules/networking"

  project_name        = var.project_name
  aws_region          = var.aws_region
  acm_certificate_arn = var.acm_certificate_arn
  production_domain   = var.production_domain
  dev_domain          = var.dev_domain
  vpc_cidr            = var.vpc_cidr
}

module "ecr" {
  source = "../modules/ecr"

  project_name = var.project_name
}
