variable "region" {
  type    = string
  default = "us-east-1"
}

variable "instance_type" {
  type        = string
  default     = "t3.small"
  description = "Free Tier eligible; validated in modules/k3s-host"
}

variable "root_volume_gb" {
  type    = number
  default = 20
}

variable "ingress_cidrs" {
  type        = list(string)
  default     = []
  description = "CIDRs allowed to reach 80/443. Empty = reachable only through SSM port forwarding."
}

# ~USD 20/month at defaults (t3.small + 20 GB gp3 + public IPv4); USD 200 of credits lasts 6 months.
variable "monthly_budget_usd" {
  type    = number
  default = 25
}

variable "budget_alert_email" {
  type        = string
  default     = null
  description = "Where budget alerts go. Set as a workspace variable; no budget is created when null."
}
