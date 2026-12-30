variable "organization" {
  type        = string
  description = "HCP Terraform organization name"
}

variable "create_organization" {
  type        = bool
  default     = false
  description = "Create the organization (true) or adopt an existing one (false)"
}

variable "organization_email" {
  type        = string
  default     = null
  description = "Admin email; required only when create_organization = true"
}

variable "github_owner" {
  type    = string
  default = "rrrgit25"
}

variable "github_repo" {
  type    = string
  default = "DevOpsPro"
}

variable "github_app_installation_name" {
  type        = string
  default     = null
  description = "Name of the HCP Terraform GitHub App installation; defaults to github_owner"
}

variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "terraform_version" {
  type    = string
  default = "~> 1.14"
}

variable "apply_role_policy_arns" {
  type        = list(string)
  default     = ["arn:aws:iam::aws:policy/AdministratorAccess"]
  description = "Policies for the apply-phase role. Narrow these for production estates."
}

variable "enable_assessments" {
  type        = bool
  default     = false
  description = "Drift detection on staging/prod/cluster. Needs a paid HCP Terraform plan; off to stay on Free."
}

variable "enable_teams" {
  type        = bool
  default     = false
  description = "Create platform/developer teams (requires an HCP Terraform plan with teams)"
}

variable "jules_api_key" {
  type        = string
  default     = null
  sensitive   = true
  description = "Jules API key (jules.google.com/settings#api); stored as a GitHub Actions secret"
}

variable "workspace_github_token" {
  type        = string
  default     = null
  sensitive   = true
  description = "Fine-grained PAT (this repo: Environments + Variables read/write) for environment workspaces"
}

variable "budget_alert_email" {
  type        = string
  default     = null
  sensitive   = true
  description = "Email for the AWS budget alarm in the cluster workspace"
}
