terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.0" }
  }

  # State and runs live in HCP Terraform: org -> project "devopspro-dev" -> workspace "devopspro-dev".
  # The organization comes from TF_CLOUD_ORGANIZATION (set by HCP Terraform during remote runs).
  cloud {
    workspaces {
      name = "devopspro-dev"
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
  name = "devopspro-dev"
  tags = {
    Project     = "devopspro"
    Environment = "dev"
    ManagedBy   = "terraform"
  }
}

module "network" {
  source             = "../../modules/network"
  name               = local.name
  cidr               = "10.10.0.0/16"
  single_nat_gateway = true
  tags               = local.tags
}

module "eks" {
  source         = "../../modules/eks"
  cluster_name   = local.name
  vpc_id         = module.network.vpc_id
  subnet_ids     = module.network.private_subnet_ids
  instance_types = ["t3.medium"]
  capacity_type  = "SPOT"
  min_size       = 1
  max_size       = 3
  desired_size   = 2
  tags           = local.tags
}
