# HCP Terraform: organization, projects, workspaces

This root manages HCP Terraform itself, as code:

```
organization (var.organization)
├── project devopspro-dev       └── workspace devopspro-dev       (environments/dev, auto-apply)
├── project devopspro-staging   └── workspace devopspro-staging   (environments/staging, auto-apply, drift detection)
├── project devopspro-prod      └── workspace devopspro-prod      (environments/prod, confirm apply, drift detection)
└── project devopspro-platform  ├── workspace devopspro-spinnaker (platform/spinnaker, confirm apply)
                                └── workspace devopspro-hcp       (this root's state, local execution)
```

- **VCS-driven:** every workspace is connected to `main` through the HCP Terraform GitHub App, and
  `trigger_patterns` scope runs to its own folder plus the modules it uses. PRs get speculative plans
  as GitHub checks, and merges plan and apply.
- **Credentials:** OIDC dynamic credentials only. Each project has its own *plan* role
  (`ReadOnlyAccess`) and *apply* role, trusted for that project and run phase only. Dev runs cannot
  assume prod roles, and no AWS keys are stored anywhere.
- **Isolation:** only `staging` and `prod` share state, and only with `devopspro-spinnaker`, which
  reads cluster names through `tfe_outputs`. Run triggers re-plan Spinnaker when either cluster changes.
- **Teams (optional, `enable_teams = true`):** `devopspro-platform` gets admin on all projects.
  `devopspro-developers` gets write on dev and read on staging and prod.
- **GitHub:** creates the `jules` issue label and, if `jules_api_key` is set, the `JULES_API_KEY` Actions secret.

## Bootstrap (once)

Prerequisites: install the HCP Terraform GitHub App (https://github.com/apps/terraform-cloud)
on `rrrgit25/DevOpsPro`, and have AWS admin credentials for the account. The installation's
name (your GitHub account, `rrrgit25`) is what `tfe_github_app_installation` looks up.

```bash
cd infra/terraform/hcp
export TFE_TOKEN=...            # user token (organization owner)
export GITHUB_TOKEN=...         # repo admin token, for the label and secret
export TF_VAR_jules_api_key=... # optional, from jules.google.com/settings#api
cp terraform.tfvars.example terraform.tfvars   # edit
terraform init && terraform apply
```

Then move this root's own state into the workspace it just created:

```hcl
# add to versions.tf
terraform {
  cloud {
    organization = "<your-org>"
    workspaces { name = "devopspro-hcp" }
  }
}
```

```bash
terraform init -migrate-state && rm terraform.tfstate*
```

Workspaces must apply in order: **staging, then prod, then spinnaker**. The Spinnaker workspace reads
outputs from the other two.
