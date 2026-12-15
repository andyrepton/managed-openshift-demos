terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 4.20.0"
    }
    rhcs = {
      source  = "terraform-redhat/rhcs"
      version = ">= 1.6.9"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

# Export the offline token as RHCS_TOKEN, as for andys-demo-cluster-tf.
provider "rhcs" {}

# Same tag handling as andys-demo-cluster-tf: ignore the tags the cluster
# (kubernetes.io/) and AutoNode (karpenter.sh/) add to Terraform-managed
# subnets and security groups.
provider "aws" {
  region = var.aws_region
  ignore_tags {
    key_prefixes = ["kubernetes.io/", "karpenter.sh/"]
  }
  default_tags {
    tags = var.default_aws_tags
  }
}

# Clusters with secondary_region = true (multi-region demos). Configured even
# when unused, with the primary region as a stand-in.
provider "aws" {
  alias  = "secondary"
  region = coalesce(var.secondary_region, var.aws_region)
  ignore_tags {
    key_prefixes = ["kubernetes.io/", "karpenter.sh/"]
  }
  default_tags {
    tags = var.default_aws_tags
  }
}
