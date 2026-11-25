terraform {
  required_version = ">= 1.11" # write-only arguments + ephemeral resources
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = "~> 5.15" }
    random  = { source = "hashicorp/random", version = "~> 3.7" }
  }
  # Remote state in Azure Storage (created by infra/bootstrap). Values in backend.hcl.
  backend "azurerm" {}
}

provider "azurerm" {
  features {
    key_vault { purge_soft_delete_on_destroy = false }
  }
  subscription_id     = var.subscription_id
  storage_use_azuread = true
}
