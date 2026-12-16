terraform {
  # The spoke_vm_admin_ssh_public_key validation refers to another variable
  # (deploy_virt), which needs Terraform 1.9 or later.
  required_version = ">= 1.9"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~>4.9.0"
    }
    time = {
      source  = "hashicorp/time"
      version = ">= 0.9.0"
    }
  }
}

