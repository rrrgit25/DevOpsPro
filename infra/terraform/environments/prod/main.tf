terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.0" }
  }

  # State and runs live in HCP Terraform: org -> project "devopspro-prod" -> workspace "devopspro-prod".
  # The organization comes from TF_CLOUD_ORGANIZATION (set by HCP Terraform during remote runs).
  cloud {
    workspaces {
      name = "devopspro-prod"
    }
  }
}

# Credentials: HCP Terraform dynamic provider credentials (OIDC) - see infra/terraform/hcp.
provider "aws" {
  region = var.region
  default_tags {
    tags = local.tags
  }
}

locals {
  name = "devopspro-prod"
  tags = {
    Project     = "devopspro"
    Environment = "prod"
    ManagedBy   = "terraform"
  }
}

module "network" {
  source             = "../../modules/network"
  name               = local.name
  cidr               = "10.20.0.0/16"
  single_nat_gateway = false
  tags               = local.tags
}

module "eks" {
  source         = "../../modules/eks"
  cluster_name   = local.name
  vpc_id         = module.network.vpc_id
  subnet_ids     = module.network.private_subnet_ids
  instance_types = ["m6i.large"]
  capacity_type  = "ON_DEMAND"
  min_size       = 3
  max_size       = 10
  desired_size   = 3
  tags           = local.tags
}
