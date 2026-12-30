variable "name" {
  type    = string
  default = "devopspro-spinnaker"
}

variable "host_cluster_name" {
  type        = string
  description = "EKS cluster that runs Spinnaker"
}

variable "namespace" {
  type    = string
  default = "spinnaker"
}

variable "service_account" {
  type        = string
  default     = "spinnaker"
  description = "Kubernetes service account used by Front50, Clouddriver and Kayenta"
}

variable "deploy_targets" {
  description = "Clusters Spinnaker deploys to, and the namespaces it may touch in each"
  type = map(object({
    cluster_name = string
    namespaces   = list(string)
  }))
}

variable "tags" {
  type    = map(string)
  default = {}
}
