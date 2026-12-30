locals {
  repo_identifier = "${var.github_owner}/${var.github_repo}"
  org             = var.create_organization ? tfe_organization.this[0].name : data.tfe_organization.this[0].name

  # One project and one workspace per environment. Differences are explicit and reviewable.
  environments = {
    dev = {
      description = "Development - auto-applied on merge"
      auto_apply  = true
      assessments = false
    }
    staging = {
      description = "Staging - auto-applied on merge"
      auto_apply  = true
      assessments = true
    }
    prod = {
      description = "Production - plans need manual confirmation"
      auto_apply  = false
      assessments = true
    }
  }

  # Only the platform project touches AWS (the shared Free Tier k3s node). Environment
  # workspaces manage GitHub deployment environments and need no AWS access at all.
  aws_projects = toset(["platform"])

  # Whether an optional secret was supplied is not itself secret.
  has_github_token  = nonsensitive(var.workspace_github_token != null)
  has_budget_email  = nonsensitive(var.budget_alert_email != null)
  has_jules_api_key = nonsensitive(var.jules_api_key != null)
}

# ---------------------------------------------------------------- organization
resource "tfe_organization" "this" {
  count = var.create_organization ? 1 : 0
  name  = var.organization
  email = var.organization_email

  lifecycle {
    precondition {
      condition     = var.organization_email != null
      error_message = "organization_email is required when create_organization = true."
    }
  }
}

data "tfe_organization" "this" {
  count = var.create_organization ? 0 : 1
  name  = var.organization
}

resource "tfe_organization_default_settings" "this" {
  organization           = local.org
  default_execution_mode = "remote"
}

# ---------------------------------------------------------------- projects
resource "tfe_project" "env" {
  for_each     = local.environments
  organization = local.org
  name         = "devopspro-${each.key}"
  description  = each.value.description
}

resource "tfe_project" "platform" {
  organization = local.org
  name         = "devopspro-platform"
  description  = "Shared Free Tier k3s cluster and HCP Terraform self-management"
}

locals {
  project_ids = merge(
    { for k, p in tfe_project.env : k => p.id },
    { platform = tfe_project.platform.id },
  )
}

# ---------------------------------------------------------------- VCS
data "tfe_github_app_installation" "this" {
  name = coalesce(var.github_app_installation_name, var.github_owner)
}

# ---------------------------------------------------------------- workspaces
resource "tfe_workspace" "env" {
  for_each          = local.environments
  organization      = local.org
  project_id        = tfe_project.env[each.key].id
  name              = "devopspro-${each.key}"
  description       = each.value.description
  working_directory = "infra/terraform/environments/${each.key}"
  terraform_version = var.terraform_version
  auto_apply        = each.value.auto_apply
  queue_all_runs    = false
  trigger_patterns  = ["infra/terraform/environments/${each.key}/**", "infra/terraform/modules/github-environment/**"]
  tag_names         = ["devopspro", each.key]

  vcs_repo {
    identifier                 = local.repo_identifier
    branch                     = "main"
    github_app_installation_id = data.tfe_github_app_installation.this.id
  }
}

resource "tfe_workspace" "cluster" {
  organization      = local.org
  project_id        = tfe_project.platform.id
  name              = "devopspro-cluster"
  description       = "Free Tier k3s node shared by dev/staging/prod, plus the AWS budget alarm"
  working_directory = "infra/terraform/platform/cluster"
  terraform_version = var.terraform_version
  auto_apply        = false
  queue_all_runs    = false
  trigger_patterns  = ["infra/terraform/platform/cluster/**", "infra/terraform/modules/k3s-host/**"]
  tag_names         = ["devopspro", "platform"]

  vcs_repo {
    identifier                 = local.repo_identifier
    branch                     = "main"
    github_app_installation_id = data.tfe_github_app_installation.this.id
  }
}

# Holds this root's own state after bootstrap; runs locally (needs TFE/GitHub/AWS admin creds).
resource "tfe_workspace" "hcp" {
  organization = local.org
  project_id   = tfe_project.platform.id
  name         = "devopspro-hcp"
  description  = "Manages this HCP Terraform organization (infra/terraform/hcp)"
  tag_names    = ["devopspro", "platform"]
}

resource "tfe_workspace_settings" "env" {
  for_each            = local.environments
  workspace_id        = tfe_workspace.env[each.key].id
  execution_mode      = "remote"
  assessments_enabled = var.enable_assessments && each.value.assessments
}

resource "tfe_workspace_settings" "cluster" {
  workspace_id        = tfe_workspace.cluster.id
  execution_mode      = "remote"
  assessments_enabled = var.enable_assessments
}

resource "tfe_workspace_settings" "hcp" {
  workspace_id   = tfe_workspace.hcp.id
  execution_mode = "local"
}

resource "tfe_variable" "budget_email" {
  count        = local.has_budget_email ? 1 : 0
  workspace_id = tfe_workspace.cluster.id
  category     = "terraform"
  key          = "budget_alert_email"
  value        = var.budget_alert_email
  sensitive    = true
}

# ---------------------------------------------------------------- GitHub token for environment workspaces
# A fine-grained PAT limited to this repository with "Environments: read and write" and
# "Variables: read and write". Stored once, attached to the three environment projects.
resource "tfe_variable_set" "github" {
  count        = local.has_github_token ? 1 : 0
  organization = local.org
  name         = "devopspro-github"
  description  = "GitHub token for managing deployment environments"
}

resource "tfe_project_variable_set" "github" {
  for_each        = local.has_github_token ? tfe_project.env : {}
  project_id      = each.value.id
  variable_set_id = tfe_variable_set.github[0].id
}

resource "tfe_variable" "github_token" {
  count           = local.has_github_token ? 1 : 0
  variable_set_id = tfe_variable_set.github[0].id
  category        = "env"
  key             = "GITHUB_TOKEN"
  value           = var.workspace_github_token
  sensitive       = true
}

# ---------------------------------------------------------------- AWS dynamic credentials (OIDC)
resource "aws_iam_openid_connect_provider" "hcp" {
  url            = "https://app.terraform.io"
  client_id_list = ["aws.workload.identity"]
}

data "aws_iam_policy_document" "trust" {
  for_each = { for pair in setproduct(local.aws_projects, ["plan", "apply"]) : "${pair[0]}-${pair[1]}" => { project = pair[0], phase = pair[1] } }

  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.hcp.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "app.terraform.io:aud"
      values   = ["aws.workload.identity"]
    }
    # Scoped to one project and one run phase (plan roles are read-only).
    condition {
      test     = "StringLike"
      variable = "app.terraform.io:sub"
      values   = ["organization:${local.org}:project:devopspro-${each.value.project}:workspace:*:run_phase:${each.value.phase}"]
    }
  }
}

resource "aws_iam_role" "hcp" {
  for_each           = data.aws_iam_policy_document.trust
  name               = "hcp-terraform-devopspro-${each.key}"
  assume_role_policy = each.value.json
}

resource "aws_iam_role_policy_attachment" "plan" {
  for_each   = local.aws_projects
  role       = aws_iam_role.hcp["${each.key}-plan"].name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

resource "aws_iam_role_policy_attachment" "apply" {
  for_each = { for pair in setproduct(local.aws_projects, var.apply_role_policy_arns) : "${pair[0]}|${pair[1]}" => { project = pair[0], arn = pair[1] } }

  role       = aws_iam_role.hcp["${each.value.project}-apply"].name
  policy_arn = each.value.arn
}

# One variable set per project carries its credentials config.
resource "tfe_variable_set" "aws" {
  for_each     = local.aws_projects
  organization = local.org
  name         = "devopspro-${each.key}-aws"
  description  = "Dynamic AWS credentials for project devopspro-${each.key}"
}

resource "tfe_project_variable_set" "aws" {
  for_each        = local.aws_projects
  project_id      = local.project_ids[each.key]
  variable_set_id = tfe_variable_set.aws[each.key].id
}

resource "tfe_variable" "aws_auth" {
  for_each        = local.aws_projects
  variable_set_id = tfe_variable_set.aws[each.key].id
  category        = "env"
  key             = "TFC_AWS_PROVIDER_AUTH"
  value           = "true"
}

resource "tfe_variable" "aws_plan_role" {
  for_each        = local.aws_projects
  variable_set_id = tfe_variable_set.aws[each.key].id
  category        = "env"
  key             = "TFC_AWS_PLAN_ROLE_ARN"
  value           = aws_iam_role.hcp["${each.key}-plan"].arn
}

resource "tfe_variable" "aws_apply_role" {
  for_each        = local.aws_projects
  variable_set_id = tfe_variable_set.aws[each.key].id
  category        = "env"
  key             = "TFC_AWS_APPLY_ROLE_ARN"
  value           = aws_iam_role.hcp["${each.key}-apply"].arn
}

resource "tfe_variable" "region" {
  for_each        = local.aws_projects
  variable_set_id = tfe_variable_set.aws[each.key].id
  category        = "terraform"
  key             = "region"
  value           = var.aws_region
}

# ---------------------------------------------------------------- teams (optional)
resource "tfe_team" "platform" {
  count        = var.enable_teams ? 1 : 0
  organization = local.org
  name         = "devopspro-platform"
}

resource "tfe_team" "developers" {
  count        = var.enable_teams ? 1 : 0
  organization = local.org
  name         = "devopspro-developers"
}

resource "tfe_team_project_access" "platform" {
  for_each   = var.enable_teams ? local.project_ids : {}
  team_id    = tfe_team.platform[0].id
  project_id = each.value
  access     = "admin"
}

# Developers can run plans/applies in dev, but only read staging and prod.
resource "tfe_team_project_access" "developers" {
  for_each   = var.enable_teams ? { for k, v in local.project_ids : k => v if k != "platform" } : {}
  team_id    = tfe_team.developers[0].id
  project_id = each.value
  access     = each.key == "dev" ? "write" : "read"
}

# ---------------------------------------------------------------- GitHub (Jules integration)
resource "github_issue_label" "jules" {
  repository  = var.github_repo
  name        = "jules"
  color       = "4285F4"
  description = "Hand this issue to the Jules coding agent"
}

resource "github_actions_secret" "jules_api_key" {
  count           = local.has_jules_api_key ? 1 : 0
  repository      = var.github_repo
  secret_name     = "JULES_API_KEY"
  plaintext_value = var.jules_api_key
}
