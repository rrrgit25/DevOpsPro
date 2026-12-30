terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.0" }
  }
  # Partial config: pass bucket via -backend-config=backend.hcl (see backend.hcl.example).
  backend "s3" {
    key          = "devopspro/prod/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }
}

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

module "github_oidc" {
  source          = "../../modules/github-oidc"
  github_repo     = var.github_repo
  role_name       = "${local.name}-github-actions"
  create_provider = false
  allowed_refs    = ["environment:prod"]
  tags            = local.tags
}
