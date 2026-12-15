variable "demo" {
  type        = string
  description = "Name of the demo this tfvars file is for. Must match the Terraform workspace (see main.tf)."
}

variable "aws_region" {
  type        = string
  default     = "eu-west-2"
  description = "Region of the clusters (the primary region for multi-region demos)."
}

variable "secondary_region" {
  type        = string
  default     = null
  description = "Region of the clusters with secondary_region = true."
}

variable "default_aws_tags" {
  type        = map(string)
  default     = {}
  description = "Tags for every AWS resource, as in andys-demo-cluster-tf."
}

variable "clusters" {
  type = map(object({
    name                         = string # 20 characters at most: IAM role names add about 38
    openshift_version            = string
    vpc_cidr                     = string # a /16, different for every cluster that is connected
    secondary_region             = optional(bool, false)
    private                      = optional(bool, false)
    multi_az                     = optional(bool, false)
    replicas                     = optional(number, 2) # 3 or more with multi_az
    upgrade_acknowledgements_for = optional(string)    # for example "4.23", for a minor upgrade
  }))
  description = "The clusters of this demo, by key."

  validation {
    condition     = alltrue([for c in values(var.clusters) : length(c.name) <= 20])
    error_message = "Cluster names must be 20 characters or fewer: the operator IAM role names add about 38 characters to them and IAM allows 64."
  }
}

variable "connect_transit_gateway" {
  type        = bool
  default     = false
  description = "Join the VPCs of the primary-region clusters with a transit gateway, with routes between them."
}

variable "irsa_roles" {
  type = map(object({
    cluster         = string # key in var.clusters
    role_name       = string
    namespace       = string
    service_account = string
    policy_arns     = list(string)
  }))
  default     = {}
  description = "IAM roles for service accounts (IRSA), by key."
}
