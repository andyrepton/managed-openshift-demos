variable "openshift_version" {
  type        = string
  default     = "4.22.12"
  description = "Desired version of OpenShift for the cluster."
}

variable "create_vpc" {
  type        = bool
  description = "Create a new VPC for the ROSA cluster."
}

variable "cluster_name" {
  type        = string
  default     = null
  description = "The name of the ROSA cluster to create."
}

variable "additional_tags" {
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

variable "private_cluster" {
  type        = bool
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
  default     = "us-east-2"
  description = "AWS region."
}

variable "default_aws_tags" {
  type        = map(string)
  default     = {}
  description = "Default tags for AWS resources."
}

variable "deploy_virt_machine_pool" {
  type        = bool
  description = "Deploy a metal node to demo OpenShift Virtualization."
}

variable "deploy_graviton_machine_pool" {
  type        = bool
  description = "Deploy a Graviton node to demo ARM containers on OpenShift."
}

variable "deploy_lokistack_machine_pool" {
  type        = bool
  description = "Deploy additional nodes for OpenShift Logging with LokiStack."
}

variable "deploy_ai_machine_pool" {
  type        = bool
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
  description = "Number of nodes in the GPU machine pool."
}

variable "ai_gpu_subnet_index" {
  type        = number
  default     = 0
  description = "Index into the private subnets list for the GPU machine pool. Use this when the GPU instance type is only available in certain AZs."
}

variable "zero_egress" {
  type        = bool
  default     = false
  description = "Build the cluster with zero egress: no NAT gateway, VPC endpoints for ECR, S3 and STS, and the zero_egress cluster property (zero-egress.tf)."
}

variable "machine_cidr" {
  type        = string
  default     = null
  description = "Machine CIDR of the cluster; must contain the VPC's subnets. Null uses the ROSA default (10.0.0.0/16), which matches the default vpc_cidr_block."
}

variable "channel" {
  type        = string
  default     = null
  description = "Update channel, <group>-<minor>, for example \"fast-5.0\". Null keeps the default."
}

variable "upgrade_acknowledgements_for" {
  type        = string
  default     = null
  description = "Acknowledge the agreements for a minor version upgrade, for example \"4.23\"."
}

variable "connected_cidrs" {
  type        = list(string)
  default     = []
  description = "CIDRs of other clusters' VPCs that may reach this cluster's workers (transit gateway or peering). Needs create_vpc = true and takes effect only when the cluster is created (connected.tf)."
}

variable "properties" {
  type        = map(string)
  default     = {}
  description = "Extra properties for ROSA."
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

variable "bgp_route_server_asn" {
  type        = string
  default     = "65000"
  description = "ASN for the AWS VPC Route Server."
}

variable "bgp_operator_namespace" {
  type        = string
  default     = "openshift-bgp-cloud-connector"
  description = "Namespace for the bgp-cloud-connector operator."
}

variable "bgp_operator_service_account" {
  type        = string
  default     = "openshift-bgp-cloud-connector-controller-manager"
  description = "Service account for the bgp-cloud-connector operator."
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

variable "cloudwatch_namespace" {
  type        = string
  default     = "openshift-logging"
  description = "Namespace for the log collector service account."
}

variable "cloudwatch_service_account" {
  type        = string
  default     = "logcollector"
  description = "Service account name for the log collector."
}
