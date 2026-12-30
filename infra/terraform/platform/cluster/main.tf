# Shared runtime for every environment: one Free Tier k3s node + a cost guardrail.
# HCP Terraform: org -> project "devopspro-platform" -> workspace "devopspro-cluster".
terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.0" }
  }

  cloud {
    workspaces {
      name = "devopspro-cluster"
    }
  }
}

# Credentials: HCP Terraform dynamic provider credentials (OIDC) - see infra/terraform/hcp.
provider "aws" {
  region = var.region
  default_tags {
    tags = {
      Project   = "devopspro"
      ManagedBy = "terraform"
    }
  }
}

module "k3s" {
  source         = "../../modules/k3s-host"
  name           = "devopspro"
  instance_type  = var.instance_type
  root_volume_gb = var.root_volume_gb
  ingress_cidrs  = var.ingress_cidrs
  repo_url       = "https://github.com/rrrgit25/DevOpsPro.git"
}

# Alerts on gross usage (credits excluded), i.e. how fast Free plan credits are being spent.
# One cost budget without actions: no AWS Budgets charge.
resource "aws_budgets_budget" "credits" {
  count        = var.budget_alert_email == null ? 0 : 1
  name         = "devopspro-monthly"
  budget_type  = "COST"
  limit_amount = tostring(var.monthly_budget_usd)
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  cost_types {
    include_credit = false
    include_refund = false
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 80
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = [var.budget_alert_email]
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "FORECASTED"
    subscriber_email_addresses = [var.budget_alert_email]
  }
}
