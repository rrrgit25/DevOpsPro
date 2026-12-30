variable "github_repo" {
  type        = string
  description = "owner/repo"
}

variable "role_name" {
  type = string
}

variable "allowed_refs" {
  type        = list(string)
  default     = ["ref:refs/heads/main", "environment:*"]
  description = "OIDC subject suffixes allowed to assume the role"
}

variable "policy_arns" {
  type    = list(string)
  default = []
}

variable "create_provider" {
  type        = bool
  default     = true
  description = "Only one GitHub OIDC provider may exist per AWS account"
}

variable "tags" {
  type    = map(string)
  default = {}
}
