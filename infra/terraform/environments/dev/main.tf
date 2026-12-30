# HCP Terraform: org -> project "devopspro-dev" -> workspace "devopspro-dev".
# Dev: every merge to main deploys (CI pins the digest, Argo CD syncs).
# The organization comes from TF_CLOUD_ORGANIZATION (set by HCP Terraform during remote runs).
# Costs nothing: the environment's workload runs as a namespace on the shared k3s node
# (infra/terraform/platform/cluster); this workspace owns its GitHub deployment environment.
terraform {
  required_version = ">= 1.10"
  required_providers {
    github = { source = "integrations/github", version = "~> 6.13" }
  }

  cloud {
    workspaces {
      name = "devopspro-dev"
    }
  }
}

variable "github_owner" {
  type    = string
  default = "rrrgit25"
}

variable "github_repo" {
  type    = string
  default = "DevOpsPro"
}

provider "github" { # GITHUB_TOKEN comes from the project's variable set (infra/terraform/hcp)
  owner = var.github_owner
}

module "environment" {
  source          = "../../modules/github-environment"
  repository      = var.github_repo
  environment     = "dev"
  branch_patterns = ["main"]
  variables = {
    NAMESPACE = "devopspro-dev"
    APP_URL   = "http://dev.devopspro.localhost:8080"
  }
}
