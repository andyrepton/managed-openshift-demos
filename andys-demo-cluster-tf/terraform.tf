terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 4.20.0"
    }
    rhcs = {
      version = ">= 1.6.9"
      source  = "terraform-redhat/rhcs"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.1"
    }

    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    osdgoogle = {
      source  = "rh-mobb/osd-google"
      version = ">= 0.0.1"
    }
    google = {
      source  = "hashicorp/google"
      version = ">= 5.0"
    }
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

provider "osdgoogle" {}

# Export token using the RHCS_TOKEN environment variable
provider "rhcs" {}

provider "aws" {
  region = var.aws_region
  # Tags the cluster (kubernetes.io/) and ROSA AutoNode (karpenter.sh/) put on
  # Terraform-managed subnets and security groups; ignore them so plans do not
  # try to remove them.
  ignore_tags {
    key_prefixes = ["kubernetes.io/", "karpenter.sh/"]
  }
  default_tags {
    tags = var.default_aws_tags
  }
}

provider "azurerm" {
  features {
    resource_group {
      prevent_deletion_if_contains_resources = false
    }
    key_vault {
      purge_soft_delete_on_destroy = true
    }
  }
  subscription_id = var.subscription_id
  # Only register Azure resource providers when an Azure cluster is built,
  # so a ROSA-only plan changes nothing in the Azure subscription.
  # "legacy" (the azurerm 4.x default; 5.0 changes the default to "none"),
  # not "core": the ARO modules create a Key Vault, key and secret, and
  # Microsoft.KeyVault is in legacy but not in core, so on a subscription where
  # it is not registered yet an ARO build with core fails. Neither set includes
  # Microsoft.RedHatOpenShift; register that once per subscription with
  # `az provider register -n Microsoft.RedHatOpenShift`.
  resource_provider_registrations = var.create_aro || var.create_aro_hcp ? "legacy" : "none"
}

provider "azapi" {}

provider "google" {
  # null rather than "" so a plan without OSD does not need a GCP project.
  project = var.gcp_project_id != "" ? var.gcp_project_id : null
}

provider "random" {}