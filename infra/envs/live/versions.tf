# Nala LIVE environment (2026-11-30): a fresh, simple build that replaces infra/envs/prod.
# Local Terraform state (terraform.tfstate in this folder, git-ignored; up.sh copies it to ~/nala-backups each run).
terraform {
  required_version = ">= 1.11"
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = "~> 5.15" }
  }
}

provider "azurerm" {
  features {
    resource_group { prevent_deletion_if_contains_resources = false }
  }
  subscription_id = var.subscription_id
  resource_providers_to_register = [
    "Microsoft.App", "Microsoft.OperationalInsights", "Microsoft.DBforPostgreSQL", "Microsoft.Storage",
  ]
}
