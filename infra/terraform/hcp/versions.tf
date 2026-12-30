# Manages HCP Terraform itself: organization -> projects (one per environment) -> workspaces.
# Bootstrap: apply locally once (see README in this folder), then migrate this root's state into
# the "devopspro-hcp" workspace it creates.
terraform {
  required_version = ">= 1.10"
  required_providers {
    tfe    = { source = "hashicorp/tfe", version = "~> 0.84" }
    aws    = { source = "hashicorp/aws", version = "~> 6.0" }
    github = { source = "integrations/github", version = "~> 6.13" }
  }
}

provider "tfe" {} # TFE_TOKEN: an organization owner or user token

provider "aws" {
  region = var.aws_region
}

provider "github" { # GITHUB_TOKEN with repo admin rights
  owner = var.github_owner
}
