# ---------- Weekly logical backup: pg_dump of the nala database into blob container pgdump/ (kept 12 weeks) ----------
# Azure's own backups (35 days, geo-redundant) restore the whole server to a point in time. This dump is a second,
# independent copy in a portable format: it can be restored into any PostgreSQL 16, anywhere, table by table.
# Runs as a Container Apps job inside the private network, signed in as its own identity (no passwords).

resource "azurerm_user_assigned_identity" "backup" {
  name                = "id-backup-${local.base}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.tags
}

resource "azurerm_storage_container" "pgdump" {
  name                  = "pgdump"
  storage_account_id    = azurerm_storage_account.data.id
  container_access_type = "private"
}

resource "azurerm_role_assignment" "backup_blob" {
  scope                = azurerm_storage_container.pgdump.id # this one container only
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.backup.principal_id
}
resource "azurerm_role_assignment" "backup_acr" {
  scope                = azurerm_container_registry.main.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_user_assigned_identity.backup.principal_id
}

resource "azurerm_container_app_job" "pgdump" {
  count                        = var.backup_image == "" ? 0 : 1
  name                         = "job-pgdump-${local.base}"
  location                     = azurerm_resource_group.main.location
  resource_group_name          = azurerm_resource_group.main.name
  container_app_environment_id = azurerm_container_app_environment.main.id
  workload_profile_name        = "Consumption"
  replica_timeout_in_seconds   = 3600
  replica_retry_limit          = 1

  schedule_trigger_config {
    cron_expression = "0 9 * * 0" # Sundays 09:00 UTC, after the maintenance hour
  }
  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.backup.id]
  }
  registry {
    server   = azurerm_container_registry.main.login_server
    identity = azurerm_user_assigned_identity.backup.id
  }
  template {
    container {
      name   = "pgdump"
      image  = var.backup_image
      cpu    = 0.5
      memory = "1Gi"
      env {
        name  = "AZURE_CLIENT_ID"
        value = azurerm_user_assigned_identity.backup.client_id
      }
      env {
        name  = "PGHOST"
        value = azurerm_postgresql_flexible_server.main.fqdn
      }
      env {
        name  = "PGUSER"
        value = azurerm_user_assigned_identity.backup.name
      }
      env {
        name  = "PGDATABASE"
        value = "nala"
      }
      env {
        name  = "STORAGE_ACCOUNT"
        value = azurerm_storage_account.data.name
      }
    }
  }
  depends_on = [azurerm_role_assignment.backup_acr, azurerm_role_assignment.backup_blob]
  tags       = local.tags
}
