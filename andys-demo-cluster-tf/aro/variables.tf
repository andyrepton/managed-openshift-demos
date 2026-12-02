variable "subscription_id" {
  type        = string
  description = "Azure Subscription ID for your cluster"
}

variable "cluster_name" {
  type        = string
  default     = "my-aro-cluster"
  description = "ARO cluster name"
}

variable "tags" {
  type = map(string)
  default = {
    environment = "development"
    owner       = "your@email.address"
  }
}

variable "location" {
  type        = string
  default     = "westeurope"
  description = "Azure region"
}

variable "pull_secret" {
  type        = string
  default     = null
  description = <<EOF
  Pull Secret for the ARO cluster
  Default null
  EOF
}

variable "openshift_version" {
  type        = string
  description = <<EOF
  ARO version
  Default "4.16.30"
  EOF
  default     = "4.20.15"
}

variable "domain" {
  type        = string
  description = "The domain for the ARO cluster to use"
}

variable "dns_zone_name" {
  type        = string
  default     = "azure-emea.mobb.cloud"
  description = "Azure DNS zone name for cluster DNS records."
}

variable "dns_zone_resource_group" {
  type        = string
  default     = "shared-services"
  description = "Resource group containing the DNS zone."
}

variable "deploy_virt" {
  type        = bool
  default     = false
  description = "Add Azure Route Server, a peered spoke VNet and a spoke test VM for demo-bgp-on-aro."
}

variable "spoke_address_space" {
  type        = list(string)
  default     = ["10.1.0.0/16"]
  description = "Address space of the spoke VNet peered with the cluster VNet (deploy_virt only)."
}

variable "spoke_vm_admin_ssh_public_key" {
  type        = string
  default     = ""
  description = "SSH public key for the spoke test VM (deploy_virt only)."

  validation {
    condition     = !var.deploy_virt || length(var.spoke_vm_admin_ssh_public_key) > 0
    error_message = "deploy_virt needs an SSH public key: export TF_VAR_aro_spoke_vm_ssh_public_key=\"$(cat ~/.ssh/id_ed25519.pub)\"."
  }
}
