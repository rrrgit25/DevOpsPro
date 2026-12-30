# HCP Terraform: org -> project "devopspro-prod" -> workspace "devopspro-prod".
# Prod: release tags only, and a maintainer must approve (then an Argo Rollouts canary).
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
      name = "devopspro-prod"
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

data "github_user" "owner" {
  username = var.github_owner
}

module "environment" {
  source            = "../../modules/github-environment"
  repository        = var.github_repo
  environment       = "prod"
  tag_patterns      = ["v*.*.*"]
  reviewer_user_ids = [tonumber(data.github_user.owner.id)]
  variables = {
    NAMESPACE = "devopspro-prod"
    APP_URL   = "http://devopspro.localhost:8080"
  }
}
