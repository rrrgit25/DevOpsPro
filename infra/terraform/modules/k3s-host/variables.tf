variable "name" {
  type = string
}

variable "cidr" {
  type    = string
  default = "10.100.0.0/16" # must not overlap k3s pods (10.42/16) or services (10.43/16)
}

# Free Tier eligible types for accounts on the AWS Free plan (opened on/after 2025-07-15).
# x86 only (the app image is linux/amd64). Anything else is refused at plan time.
variable "instance_type" {
  type    = string
  default = "t3.small"
  validation {
    condition     = contains(["t3.micro", "t3.small", "c7i-flex.large", "m7i-flex.large"], var.instance_type)
    error_message = "instance_type must be AWS Free Tier eligible x86 (t3.micro, t3.small, c7i-flex.large, m7i-flex.large)."
  }
}

variable "root_volume_gb" {
  type    = number
  default = 20
  validation {
    condition     = var.root_volume_gb >= 8 && var.root_volume_gb <= 30
    error_message = "root_volume_gb must be 8-30 GB (30 GB is the Free Tier EBS allowance)."
  }
}

# Empty by default: no inbound traffic at all; reach the node through SSM Session Manager.
variable "ingress_cidrs" {
  type        = list(string)
  default     = []
  description = "CIDRs allowed to reach HTTP/HTTPS (80/443). Never 0.0.0.0/0 unless you mean it."
}

variable "k3s_version" {
  type    = string
  default = "v1.37.4+k3s1"
}

variable "argocd_version" {
  type    = string
  default = "v3.6.7"
}

variable "repo_url" {
  type        = string
  description = "Git repository Argo CD bootstraps from"
}

variable "repo_revision" {
  type    = string
  default = "main"
}

variable "tags" {
  type    = map(string)
  default = {}
}
