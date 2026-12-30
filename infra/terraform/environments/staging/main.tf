# HCP Terraform: org -> project "devopspro-staging" -> workspace "devopspro-staging".
# Staging: every vX.Y.Z release tag deploys automatically.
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
      name = "devopspro-staging"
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
  source       = "../../modules/github-environment"
  repository   = var.github_repo
  environment  = "staging"
  tag_patterns = ["v*.*.*"]
  variables = {
    NAMESPACE = "devopspro-staging"
    APP_URL   = "http://staging.devopspro.localhost:8080"
  }
}
