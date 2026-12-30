# HCP Terraform: organization, projects, workspaces

This root manages HCP Terraform itself, as code:

```
organization (var.organization)
├── project devopspro-dev       └── workspace devopspro-dev      (environments/dev, auto-apply)
├── project devopspro-staging   └── workspace devopspro-staging  (environments/staging, auto-apply)
├── project devopspro-prod      └── workspace devopspro-prod     (environments/prod, confirm apply)
└── project devopspro-platform  ├── workspace devopspro-cluster  (platform/cluster, confirm apply)
                                └── workspace devopspro-hcp      (this root's state, local execution)
```

Everything fits the free tiers: HCP Terraform Free (well under 500 managed resources) and the
AWS Free plan. Only `devopspro-cluster` creates AWS resources (one Free Tier EC2 node with k3s,
plus a budget alarm). The environment workspaces manage GitHub deployment environments and
cost nothing.

- **VCS-driven:** every workspace is connected to `main` through the HCP Terraform GitHub App, and
  `trigger_patterns` scope runs to its own folder plus the modules it uses. PRs get speculative plans
  as GitHub checks, and merges plan and apply.
- **AWS credentials:** OIDC dynamic credentials, for the platform project only: a *plan* role
  (`ReadOnlyAccess`) and an *apply* role, each trusted for that project and run phase. Environment
  projects get no AWS access at all, and no AWS keys are stored anywhere.
- **GitHub credentials:** `workspace_github_token` (a fine-grained PAT for this repo with
  *Environments* and *Variables* read/write) goes into one sensitive variable set attached to the
  three environment projects.
- **Drift detection (optional, `enable_assessments = true`):** health assessments on staging, prod
  and the cluster. Needs a paid HCP Terraform plan, so it is off by default.
- **Teams (optional, `enable_teams = true`):** `devopspro-platform` gets admin on all projects.
  `devopspro-developers` gets write on dev and read on staging and prod.
- **Jules:** creates the `jules` issue label and, if `jules_api_key` is set, the `JULES_API_KEY` Actions secret.

## Bootstrap (once)

Prerequisites: install the HCP Terraform GitHub App (https://github.com/apps/terraform-cloud)
on `rrrgit25/DevOpsPro`, and have AWS admin credentials for the Free plan account. The
installation's name (your GitHub account, `rrrgit25`) is what `tfe_github_app_installation` looks up.

```bash
cd infra/terraform/hcp
export TFE_TOKEN=...                      # user token (organization owner)
export GITHUB_TOKEN=...                   # repo admin token, for the label and secret
export TF_VAR_workspace_github_token=...  # fine-grained PAT for the environment workspaces
export TF_VAR_budget_alert_email=...      # optional: AWS budget alerts
export TF_VAR_jules_api_key=...           # optional, from jules.google.com/settings#api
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

Workspaces are independent; apply them in any order. `devopspro-cluster` waits for a confirm.
