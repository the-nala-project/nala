terraform {
  required_version = ">= 1.11"
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = "~> 5.15" }
  }
  # Remote state in the same Azure Storage account as dev (infra/bootstrap), its own blob: nala-prod.tfstate.
  backend "azurerm" {}
}

provider "azurerm" {
  features {
    key_vault { purge_soft_delete_on_destroy = false }
    resource_group { prevent_deletion_if_contains_resources = true }
  }
  subscription_id     = var.subscription_id
  storage_use_azuread = true
  # Register the Azure services prod needs (Container Apps, registry, logs are new on this subscription).
  resource_providers_to_register = [
    "Microsoft.App",
    "Microsoft.ContainerRegistry",
    "Microsoft.OperationalInsights",
    "Microsoft.DBforPostgreSQL",
    "Microsoft.KeyVault",
    "Microsoft.Storage",
    "Microsoft.Network",
    "Microsoft.Compute",
    "Microsoft.DevTestLab",
    "Microsoft.Consumption",
    "Microsoft.Insights", # diagnostic settings (logs)
  ]
}
