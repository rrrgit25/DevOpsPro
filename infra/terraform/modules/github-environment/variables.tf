variable "repository" {
  type = string
}

variable "environment" {
  type = string
}

variable "reviewer_user_ids" {
  type        = list(number)
  default     = []
  description = "GitHub user ids that must approve deployments (empty = no approval)"
}

variable "branch_patterns" {
  type    = list(string)
  default = []
}

variable "tag_patterns" {
  type    = list(string)
  default = []
}

variable "variables" {
  type        = map(string)
  default     = {}
  description = "Non-secret GitHub Actions environment variables"
}
