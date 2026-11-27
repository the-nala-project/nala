# Bootstrap: creates the place Terraform keeps its state (run once, from your Mac).
# Equivalent of the bucket OCI Resource Manager uses behind a stack.
terraform {
  required_version = ">= 1.11"
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = "~> 5.15" }
  }
  # Bootstrap keeps its own small state locally (infra/bootstrap/terraform.tfstate, git-ignored).
}

provider "azurerm" {
  features {}
  subscription_id     = var.subscription_id
  storage_use_azuread = true
}

variable "subscription_id" { type = string }
variable "location" {
  type    = string
  default = "eastus2"
}
variable "state_account_name" {
  type        = string
  description = "Globally unique, 3-24 lowercase letters/digits, e.g. nalatfstate<random>"
}

data "azurerm_client_config" "me" {}

resource "azurerm_resource_group" "tfstate" {
  name     = "rg-nala-tfstate"
  location = var.location
  tags     = { project = "nala", purpose = "terraform-state" }
}

resource "azurerm_storage_account" "tfstate" {
  name                            = var.state_account_name
  resource_group_name             = azurerm_resource_group.tfstate.name
  location                        = azurerm_resource_group.tfstate.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  shared_access_key_enabled       = false # Entra ID only, no account keys
  allow_nested_items_to_be_public = false
  blob_properties {
    versioning_enabled = true # every state version kept, like OCI object versioning
    delete_retention_policy { days = 30 }
    container_delete_retention_policy { days = 30 } # a deleted tfstate container can be restored for 30 days
  }
  tags = { project = "nala", purpose = "terraform-state" }
}

resource "azurerm_storage_container" "tfstate" {
  name                  = "tfstate"
  storage_account_id    = azurerm_storage_account.tfstate.id
  container_access_type = "private"
}

# Let whoever runs bootstrap (you) read/write state blobs.
resource "azurerm_role_assignment" "me_state" {
  scope                = azurerm_storage_account.tfstate.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azurerm_client_config.me.object_id
}

output "backend_config" {
  value = <<-EOT
    resource_group_name  = "${azurerm_resource_group.tfstate.name}"
    storage_account_name = "${azurerm_storage_account.tfstate.name}"
    container_name       = "${azurerm_storage_container.tfstate.name}"
    key                  = "nala-dev.tfstate"
    use_azuread_auth     = true
  EOT
}
