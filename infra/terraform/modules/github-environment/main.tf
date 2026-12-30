# One GitHub deployment environment: who may deploy (branch/tag policy), who must approve,
# and the environment's non-secret settings. Free on public repositories.
resource "github_repository_environment" "this" {
  repository  = var.repository
  environment = var.environment
  # Single-maintainer repo: the owner may approve their own release.
  prevent_self_review = false

  dynamic "reviewers" {
    for_each = length(var.reviewer_user_ids) > 0 ? [1] : []
    content {
      users = var.reviewer_user_ids
    }
  }

  deployment_branch_policy {
    protected_branches     = false
    custom_branch_policies = true
  }
}

resource "github_repository_environment_deployment_policy" "branch" {
  for_each       = toset(var.branch_patterns)
  repository     = var.repository
  environment    = github_repository_environment.this.environment
  branch_pattern = each.value
}

resource "github_repository_environment_deployment_policy" "tag" {
  for_each    = toset(var.tag_patterns)
  repository  = var.repository
  environment = github_repository_environment.this.environment
  tag_pattern = each.value
}

resource "github_actions_environment_variable" "this" {
  for_each      = var.variables
  repository    = var.repository
  environment   = github_repository_environment.this.environment
  variable_name = each.key
  value         = each.value
}
