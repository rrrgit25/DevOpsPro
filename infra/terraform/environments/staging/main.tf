terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.0" }
  }

  # State and runs live in HCP Terraform: org -> project "devopspro-staging" -> workspace "devopspro-staging".
  # The organization comes from TF_CLOUD_ORGANIZATION (set by HCP Terraform during remote runs).
  cloud {
    workspaces {
      name = "devopspro-staging"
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
  name = "devopspro-staging"
  tags = {
    Project     = "devopspro"
    Environment = "staging"
    ManagedBy   = "terraform"
  }
}

module "network" {
  source             = "../../modules/network"
  name               = local.name
  cidr               = "10.30.0.0/16"
  single_nat_gateway = true
  tags               = local.tags
}

module "eks" {
  source         = "../../modules/eks"
  cluster_name   = local.name
  vpc_id         = module.network.vpc_id
  subnet_ids     = module.network.private_subnet_ids
  instance_types = ["t3.large"]
  capacity_type  = "ON_DEMAND"
  min_size       = 2
  max_size       = 4
  desired_size   = 2
  tags           = local.tags
}
