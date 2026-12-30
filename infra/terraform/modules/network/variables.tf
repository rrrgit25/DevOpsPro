variable "name" {
  type = string
}

variable "cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "az_count" {
  type    = number
  default = 3
}

variable "single_nat_gateway" {
  type        = bool
  default     = true
  description = "Cheaper for non-prod; set false in prod for per-AZ NAT redundancy"
}

variable "tags" {
  type    = map(string)
  default = {}
}
