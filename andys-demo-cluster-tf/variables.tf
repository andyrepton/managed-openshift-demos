variable "rosa_openshift_version" {
  type        = string
  default     = "4.22.12"
  description = "Desired version of OpenShift for the ROSA cluster."
}

variable "rosa_channel" {
  type        = string
  default     = null
  description = "ROSA update channel, <group>-<minor>, for example \"fast-5.0\". Null keeps the default (stable for the installed minor). Set it to the next minor's channel before upgrading to that minor; new minors can reach fast before stable."
}

variable "rosa_upgrade_acknowledgements_for" {
  type        = string
  default     = null
  description = "Acknowledge the version gates for a ROSA minor or major version upgrade, for example \"5.0\"."
}

variable "aro_openshift_version" {
  type        = string
  default     = "4.20.15"
  description = "Desired version of OpenShift for the ARO cluster."
}

variable "aro_location" {
  type        = string
  default     = "westeurope"
  description = "Azure region for the ARO cluster."
}

variable "aro_deploy_virt" {
  type        = bool
  default     = false
  description = "Add Azure Route Server, a peered spoke VNet and a spoke test VM for demo-bgp-on-aro."
}

variable "aro_spoke_vm_ssh_public_key" {
  type        = string
  default     = ""
  description = "SSH public key for the spoke test VM (aro_deploy_virt only). Set with TF_VAR_aro_spoke_vm_ssh_public_key."
}

variable "osd_openshift_version" {
  type        = string
  default     = "4.22.13"
  description = "Desired version of OpenShift for the OSD cluster."
}

variable "create_rosa" {
  type        = bool
  default     = false
  description = "Create a ROSA HCP cluster."
}

variable "create_aro" {
  type        = bool
  default     = false
  description = "Create an ARO cluster."
}

variable "create_aro_hcp" {
  type        = bool
  default     = false
  description = "Create an ARO HCP cluster with MIWI auth."
}

variable "create_osd" {
  type        = bool
  default     = false
  description = "Create an OSD cluster on GCP."
}

variable "create_vpc" {
  type        = bool
  default     = true
  description = "Create a new VPC for the ROSA cluster."
}

variable "subscription_id" {
  type        = string
  default     = ""
  description = "Azure Subscription ID. Required when create_aro is true."
}

variable "cluster_name" {
  type        = string
  default     = null
  description = "The name of the cluster to create. Used as default for product-specific name variables."
}

variable "rosa_cluster_name" {
  type        = string
  default     = null
  description = "ROSA cluster name. Defaults to cluster_name if not set."
}

variable "aro_cluster_name" {
  type        = string
  default     = null
  description = "ARO Classic cluster name. Defaults to cluster_name if not set."
}

variable "aro_hcp_cluster_name" {
  type        = string
  default     = null
  description = "ARO HCP cluster name. Defaults to cluster_name if not set."
}

variable "tags" {
  type        = map(string)
  default     = {}
  description = "Additional AWS resource tags."
}

variable "multi_az" {
  type        = bool
  default     = true
  description = "Multi AZ cluster for high availability."
}

variable "path" {
  type        = string
  default     = null
  description = "(Optional) The ARN path for the account/operator roles and their policies."
}

variable "machine_type" {
  type        = string
  default     = "m5.xlarge"
  description = "The AWS instance type for the default worker pool."
}

variable "worker_node_replicas" {
  type        = number
  default     = 3
  description = "Number of worker nodes. Single zone clusters need at least 2, multizone need at least 3."
}

variable "autoscaling_enabled" {
  type        = bool
  default     = false
  description = "Enable autoscaling. Requires min_replicas and max_replicas."
}

variable "min_replicas" {
  type        = number
  default     = 3
  description = "Minimum number of replicas for autoscaling."
}

variable "max_replicas" {
  type        = number
  default     = 3
  description = "Maximum number of replicas for autoscaling."
}

variable "proxy" {
  type = object({
    http_proxy              = string
    https_proxy             = string
    additional_trust_bundle = optional(string)
    no_proxy                = optional(string)
  })
  default     = null
  description = "Cluster-wide HTTP or HTTPS proxy settings."
}

variable "aws_subnet_ids" {
  type        = list(string)
  default     = []
  description = "Subnet IDs to use when create_vpc is false."
}

variable "rosa_zero_egress" {
  type        = bool
  default     = false
  description = "Build the ROSA cluster with zero egress (no outbound internet path; Red Hat images from the regional ECR mirror over VPC endpoints). Needs create_vpc = true. See zero_egress_rosa.tfvars."
}

variable "private_cluster" {
  type        = bool
  default     = false
  description = "Make the cluster private."
}

variable "vpc_name" {
  type        = string
  default     = "poc-andyr-vpc"
  description = "VPC name."
}

variable "vpc_cidr_block" {
  type        = string
  default     = "10.0.0.0/16"
  description = "CIDR block for the VPC."
}

variable "private_subnet_cidrs" {
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
  description = "CIDR blocks for private subnets."
}

variable "public_subnet_cidrs" {
  type        = list(string)
  default     = ["10.0.101.0/24", "10.0.102.0/24", "10.0.103.0/24"]
  description = "CIDR blocks for public subnets."
}

variable "single_nat_gateway" {
  type        = bool
  default     = false
  description = "Use a single NAT gateway instead of one per subnet."
}

variable "aws_region" {
  type        = string
  default     = "eu-west-2"
  description = "AWS region."
}

variable "default_aws_tags" {
  type        = map(string)
  default     = {}
  description = "Default tags for AWS resources."
}

variable "default_azure_tags" {
  type        = map(string)
  default     = {}
  description = "Default tags for Azure resources."
}

variable "deploy_virt_machine_pool" {
  type        = bool
  default     = false
  description = "Deploy a metal node to demo OpenShift Virtualization."
}

variable "deploy_graviton_machine_pool" {
  type        = bool
  default     = false
  description = "Deploy a Graviton node to demo ARM containers on OpenShift."
}

variable "deploy_lokistack_machine_pool" {
  type        = bool
  default     = false
  description = "Deploy additional nodes for OpenShift Logging with LokiStack."
}

variable "deploy_ai_machine_pool" {
  type        = bool
  default     = false
  description = "Deploy additional nodes for OpenShift AI."
}

variable "ai_gpu_instance_type" {
  type        = string
  default     = "g7e.2xlarge"
  description = "AWS instance type for the GPU machine pool."
}

variable "ai_gpu_replicas" {
  type        = number
  default     = 1
  description = "Number of nodes in the GPU machine pool. Each model in the open-source-models demo needs one GPU."
}

variable "ai_gpu_subnet_index" {
  type        = number
  default     = 0
  description = "Index into the private subnets list for the GPU machine pool. Use this when the GPU instance type is only available in certain AZs."
}

variable "deploy_bgp" {
  type        = bool
  default     = false
  description = "Deploy AWS VPC Route Server and IAM resources for BGP routing."
}

variable "deploy_bgp_test_instance" {
  type        = bool
  default     = false
  description = "With deploy_bgp, add an SSM-managed EC2 instance in the VPC for demo-bgp-on-rosa's reachability check."
}

variable "deploy_cloudwatch_logging" {
  type        = bool
  default     = false
  description = "Create IAM role for forwarding logs to CloudWatch via IRSA."
}

variable "deploy_ack_s3" {
  type        = bool
  default     = false
  description = "Create IAM role for the ACK S3 controller via IRSA."
}

variable "deploy_cloudwatch_metrics" {
  type        = bool
  default     = false
  description = "Create IAM role for the CloudWatch metrics agent via IRSA."
}

variable "deploy_autonode" {
  type        = bool
  default     = false
  description = "Create the IAM role and discovery tags for ROSA AutoNode."
}

variable "domain" {
  type        = string
  default     = ""
  description = "Domain for the ARO cluster. Required when create_aro is true."
}

variable "aro_hcp_location" {
  type        = string
  default     = "uksouth"
  description = "Azure region for the ARO HCP cluster."
}

variable "aro_hcp_cluster_version" {
  type        = string
  default     = "4.22"
  description = "OpenShift version stream (MAJOR.MINOR) for the ARO HCP cluster. Patch is managed by the platform."
}

variable "aro_hcp_node_pool_version" {
  type        = string
  default     = "4.22.9"
  description = "OpenShift version (X.Y.Z) for the ARO HCP node pools."
}

variable "aro_hcp_node_pools" {
  description = "ARO HCP node pools keyed by ARM name."
  type = map(object({
    vm_size                   = string
    replicas                  = optional(number, 2)
    min_replicas              = optional(number)
    max_replicas              = optional(number)
    version                   = optional(string)
    channel                   = optional(string)
    disk_size_gib             = optional(number)
    disk_storage_account_type = optional(string)
    disk_type                 = optional(string)
    disk_encryption_set       = optional(string)
    availability_zone         = optional(string)
    encryption_at_host        = optional(bool)
    subnet_id                 = optional(string)
    auto_repair               = optional(bool)
    node_drain_timeout        = optional(number)
    labels                    = optional(map(string), {})
    taints = optional(list(object({
      key    = string
      value  = string
      effect = string
    })), [])
    tags = optional(map(string), {})
  }))
  default = {
    np-1 = {
      vm_size           = "Standard_D4s_v6"
      replicas          = 2
      availability_zone = "1"
    }
  }
}

variable "aro_hcp_api_visibility" {
  type        = string
  default     = "Public"
  description = "ARO HCP API visibility: Public or Private."
}

variable "aro_hcp_ingress_visibility" {
  type        = string
  default     = "Public"
  description = "ARO HCP ingress visibility: Public, Private, or Disabled."
}

variable "aro_hcp_enable_external_auth" {
  type        = bool
  default     = true
  description = "Configure Entra ID external authentication for ARO HCP console and CLI."
}

variable "pull_secret_path" {
  type        = string
  default     = null
  description = "Path to a pull secret file for the cluster."
}

variable "gcp_project_id" {
  type        = string
  default     = ""
  description = "GCP project ID. Required when create_osd is true."
}

variable "gcp_project_number" {
  type        = string
  default     = ""
  description = "GCP project number. Required when create_osd is true."
}

variable "osd_cluster_name" {
  type        = string
  default     = null
  description = "OSD cluster name. Defaults to cluster_name if not set."
}

variable "osd_cloud_region" {
  type        = string
  default     = "us-central1"
  description = "GCP region for the OSD cluster."
}

variable "osd_compute_nodes" {
  type        = number
  default     = 4
  description = "Number of compute nodes for the OSD cluster. Minimum 4."
}

variable "osd_role_prefix" {
  type        = string
  default     = null
  description = "Prefix for the OSD cluster's GCP custom roles. Defaults to the cluster name without dashes (poc-andyr2 gives pocandyr2). Set it to rebuild a cluster with the same name within about 37 days of destroying it, since GCP reserves deleted role IDs."

  validation {
    condition     = var.osd_role_prefix == null || can(regex("^[a-zA-Z0-9]{1,16}$", var.osd_role_prefix))
    error_message = "osd_role_prefix must be 1 to 16 letters or digits."
  }
}

variable "osd_deploy_virt_machine_pool" {
  type        = bool
  default     = false
  description = "Add a bare-metal machine pool to the OSD cluster for OpenShift Virtualization."
}

variable "osd_virt_machine_type" {
  type        = string
  default     = "c3-standard-192-metal"
  description = "GCP bare-metal machine type for the OSD virtualization pool (osd_deploy_virt_machine_pool). GCP offers C3 metal only in some zones; see demo-openshift-virt-on-osd."
}

variable "osd_availability_zones" {
  type        = list(string)
  default     = null
  description = "Zone for a single-AZ OSD cluster, for example [\"europe-west4-c\"]. Null lets OCM choose. Set it when the cluster needs a machine type that only some zones offer, such as C3 metal."
}

variable "osd_compute_machine_type" {
  type        = string
  default     = "custom-4-16384"
  description = "GCP machine type for OSD compute nodes."
}
