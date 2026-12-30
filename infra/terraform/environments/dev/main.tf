terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.0" }
  }
  # Partial config: pass bucket via -backend-config=backend.hcl (see backend.hcl.example).
  backend "s3" {
    key          = "devopspro/dev/terraform.tfstate"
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

module "github_oidc" {
  source          = "../../modules/github-oidc"
  github_repo     = var.github_repo
  role_name       = "${local.name}-github-actions"
  create_provider = true
  allowed_refs    = ["environment:dev"]
  tags            = local.tags
}
