output "organization" {
  value = local.org
}

output "projects" {
  value = { for k, id in local.project_ids : k => id }
}

output "workspaces" {
  value = merge(
    { for k, w in tfe_workspace.env : k => w.html_url },
    { spinnaker = tfe_workspace.spinnaker.html_url, hcp = tfe_workspace.hcp.html_url },
  )
}
