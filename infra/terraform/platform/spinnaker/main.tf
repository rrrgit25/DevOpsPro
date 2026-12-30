# Spinnaker's AWS footprint. Lives in HCP Terraform project "devopspro-platform",
# workspace "devopspro-spinnaker", and reads cluster details from the per-environment
# workspaces through remote state sharing (tfe_outputs).
terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.0" }
    tfe = { source = "hashicorp/tfe", version = "~> 0.84" }
  }

  cloud {
    workspaces {
      name = "devopspro-spinnaker"
    }
  }
}

provider "aws" {
  region = var.region
  default_tags {
    tags = {
      Project     = "devopspro"
      Environment = "platform"
      ManagedBy   = "terraform"
    }
  }
}

variable "region" {
  type    = string
  default = "us-east-1"
}

variable "tfc_organization" {
  type        = string
  description = "HCP Terraform organization (set by the hcp root as a workspace variable)"
}

data "tfe_outputs" "staging" {
  organization = var.tfc_organization
  workspace    = "devopspro-staging"
}

data "tfe_outputs" "prod" {
  organization = var.tfc_organization
  workspace    = "devopspro-prod"
}

module "spinnaker" {
  source = "../../modules/spinnaker"

  # Spinnaker runs in the prod cluster's "spinnaker" namespace. For larger estates,
  # give it a dedicated management cluster instead.
  host_cluster_name = data.tfe_outputs.prod.nonsensitive_values.cluster_name

  deploy_targets = {
    staging = {
      cluster_name = data.tfe_outputs.staging.nonsensitive_values.cluster_name
      namespaces   = ["devopspro-staging"]
    }
    prod = {
      cluster_name = data.tfe_outputs.prod.nonsensitive_values.cluster_name
      namespaces   = ["devopspro-prod"]
    }
  }
}

output "bucket_name" {
  value = module.spinnaker.bucket_name
}

output "role_arn" {
  value = module.spinnaker.role_arn
}
