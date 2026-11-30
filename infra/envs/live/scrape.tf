# Scheduled scraper (BJ Nov 30 2026). A Container Apps job runs infra/docker/scrape.sh on a schedule:
# fetch the broker sites -> blob scrape/incoming/<run>/ -> load into the database -> move to scrape/loaded/<run>/,
# deleted 10 days later by the lifecycle rule below ("until it is in the database, plus 10 days").
# Nothing here exists until collector_image is set (the job), so applying this file early only adds the empty container
# and the lifecycle rule. The loader's database login (nala_loader) is made by up.sh from .env.live (LOADER_PASSWORD).

variable "collector_image" {
  type        = string
  default     = ""
  description = "ghcr.io/the-nala-project/nala-collector:<sha>; empty = no scrape job yet"
}
variable "scrape_schedule" {
  type        = string
  default     = "0 6 * * 1" # Mondays 06:00 UTC (01:00 Eastern): weekly
  description = "Cron (UTC) for the scrape job"
}
variable "scrape_sites" {
  type = string
  # url|sitemap-filter. Left out: Crusader (its sitemap does not list its boats), Southpaw (answers 403 to our bot)
  default = "https://hinckleybrokerage.com|inventory https://www.wellingtonyachts.com|listing https://www.curtisstokes.net|listing https://knot10.com|boat https://www.northpointyachtsales.com|boat https://cmafyachtdonation.org|post"
}
variable "scrape_limit" {
  type    = number
  default = 1000
}
variable "db_loader_password" {
  type      = string
  default   = ""
  sensitive = true
}

resource "azurerm_storage_container" "scrape" {
  name                  = "scrape"
  storage_account_id    = azurerm_storage_account.bronze.id
  container_access_type = "private"
}

resource "azurerm_storage_management_policy" "retention" {
  storage_account_id = azurerm_storage_account.bronze.id
  rule {
    name    = "scrape-loaded-10-days"
    enabled = true
    filters {
      blob_types   = ["blockBlob"]
      prefix_match = ["scrape/loaded/"]
    }
    actions {
      base_blob {
        delete_after_days_since_modification_greater_than = 10
      }
    }
  }
}

resource "azurerm_user_assigned_identity" "scrape" {
  name                = "id-scrape-${var.name}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.tags
}

resource "azurerm_role_assignment" "scrape_blob" {
  scope                = azurerm_storage_container.scrape.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.scrape.principal_id
}

resource "azurerm_container_app_job" "scrape" {
  count                        = var.collector_image == "" || var.db_loader_password == "" ? 0 : 1
  name                         = "job-scrape-${var.name}"
  location                     = azurerm_resource_group.main.location
  resource_group_name          = azurerm_resource_group.main.name
  container_app_environment_id = azurerm_container_app_environment.main.id
  replica_timeout_in_seconds   = 4 * 3600 # polite fetching of ~1,300 pages
  replica_retry_limit          = 0        # a failed site stays in incoming/; next week's run tries again
  schedule_trigger_config {
    cron_expression = var.scrape_schedule
  }
  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.scrape.id]
  }
  secret {
    name  = "database-url"
    value = "postgres://nala_loader:${urlencode(var.db_loader_password)}@${azurerm_postgresql_flexible_server.main.fqdn}:5432/nala?sslmode=require"
  }
  template {
    container {
      name   = "scrape"
      image  = var.collector_image
      cpu    = 0.5
      memory = "1Gi"
      env {
        name        = "DATABASE_URL"
        secret_name = "database-url"
      }
      env {
        name  = "AZURE_CLIENT_ID"
        value = azurerm_user_assigned_identity.scrape.client_id
      }
      env {
        name  = "STORAGE_ACCOUNT"
        value = azurerm_storage_account.bronze.name
      }
      env {
        name  = "SITES"
        value = var.scrape_sites
      }
      env {
        name  = "LIMIT"
        value = tostring(var.scrape_limit)
      }
    }
  }
  tags = local.tags
}
