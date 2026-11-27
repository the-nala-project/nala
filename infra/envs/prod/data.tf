# ---------- Identity the web app runs as (pulls its image, reads Key Vault and blob, signs in to PostgreSQL) ----------
resource "azurerm_user_assigned_identity" "web" {
  name                = "id-web-${local.base}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.tags
}

# ---------- Key Vault: app secrets (Stripe keys later). Values never go in the repo or in Terraform state ----------
resource "azurerm_key_vault" "main" {
  name                          = "kv-${local.base}-${var.name_suffix}"
  location                      = azurerm_resource_group.main.location
  resource_group_name           = azurerm_resource_group.main.name
  tenant_id                     = data.azurerm_client_config.me.tenant_id
  sku_name                      = "standard"
  rbac_authorization_enabled    = true
  soft_delete_retention_days    = 90
  purge_protection_enabled      = true # prod: a deleted vault or secret can be recovered for 90 days
  public_network_access_enabled = true # but the firewall below lets in only the web tier and BJ's IP
  network_acls {
    default_action             = "Deny"
    bypass                     = "AzureServices"
    ip_rules                   = var.admin_ip_addresses
    virtual_network_subnet_ids = [azurerm_subnet.apps.id]
  }
  tags = local.tags
}

resource "azurerm_role_assignment" "me_kv" {
  scope                = azurerm_key_vault.main.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.me.object_id
}
resource "azurerm_role_assignment" "web_kv" {
  scope                = azurerm_key_vault.main.id
  role_definition_name = "Key Vault Secrets User" # read only
  principal_id         = azurerm_user_assigned_identity.web.principal_id
}

# ---------- Blob storage: private endpoint for Azure; firewall refuses everyone else but BJ's IP ----------
resource "azurerm_storage_account" "data" {
  name                            = "stnalaprod${var.name_suffix}"
  resource_group_name             = azurerm_resource_group.main.name
  location                        = azurerm_resource_group.main.location
  account_tier                    = "Standard"
  account_replication_type        = "GRS" # 3 copies here + 3 in East US 2 (bronze is the irreplaceable raw source)
  min_tls_version                 = "TLS1_2"
  shared_access_key_enabled       = false # Entra sign-in only
  allow_nested_items_to_be_public = false
  # The web tier and jump host use the private endpoint. The internet is refused, except BJ's home IP so the
  # Mac can upload bronze_local (az storage blob upload-batch --auth-mode login). Set Disabled to close that.
  public_network_access = var.storage_admin_ip_access ? "Enabled" : "Disabled"
  network_rules {
    default_action = "Deny"
    bypass         = ["AzureServices"]
    ip_rules       = var.storage_admin_ip_access ? var.admin_ip_addresses : []
  }
  blob_properties {
    versioning_enabled = true
    delete_retention_policy { days = 30 }
    container_delete_retention_policy { days = 30 }
  }
  tags = local.tags
}

resource "azurerm_storage_container" "bronze" {
  name                  = "bronze"
  storage_account_id    = azurerm_storage_account.data.id
  container_access_type = "private"
}
resource "azurerm_storage_container" "exports" {
  name                  = "exports"
  storage_account_id    = azurerm_storage_account.data.id
  container_access_type = "private"
}

resource "azurerm_storage_management_policy" "data" {
  storage_account_id = azurerm_storage_account.data.id
  rule {
    name    = "pgdump-12-weeks" # weekly database dumps are kept 12 weeks, then deleted
    enabled = true
    filters {
      blob_types   = ["blockBlob"]
      prefix_match = ["pgdump/"]
    }
    actions {
      base_blob { delete_after_days_since_modification_greater_than = 84 }
      version { delete_after_days_since_creation = 84 }
    }
  }
  rule {
    name    = "bronze-to-cool"
    enabled = true
    filters {
      blob_types   = ["blockBlob"]
      prefix_match = ["bronze/"]
    }
    actions {
      base_blob { tier_to_cool_after_days_since_modification_greater_than = 30 }
    }
  }
}

resource "azurerm_role_assignment" "me_blob" {
  scope                = azurerm_storage_account.data.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azurerm_client_config.me.object_id
}
resource "azurerm_role_assignment" "web_blob" {
  scope                = azurerm_storage_account.data.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.web.principal_id
}

resource "azurerm_private_endpoint" "blob" {
  name                = "pe-blob-${local.base}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  subnet_id           = azurerm_subnet.pe.id
  private_service_connection {
    name                           = "psc-blob-${local.base}"
    private_connection_resource_id = azurerm_storage_account.data.id
    subresource_names              = ["blob"]
    is_manual_connection           = false
  }
  private_dns_zone_group {
    name                 = "blob"
    private_dns_zone_ids = [azurerm_private_dns_zone.blob.id]
  }
  tags = local.tags
}

# ---------- PostgreSQL 16: inside the VNet (delegated subnet), no public endpoint, Entra sign-in only ----------
resource "azurerm_postgresql_flexible_server" "main" {
  name                = "psql-${local.base}-${var.name_suffix}"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  version             = "16"

  sku_name     = "B_Standard_B1ms" # smallest; dev already uses the free 750 hours, so prod is billed
  zone         = "1"
  storage_mb   = 32768
  storage_tier = "P4"

  backup_retention_days        = 35                # the longest Azure allows: restore to any minute of the last 5 weeks
  geo_redundant_backup_enabled = var.pg_geo_backup # copy of backups in the paired region (East US 2). Set only at creation

  # Azure patches the server in this hour (UTC). 07:00 UTC = 02:00 Eastern in winter, 03:00 in summer. 0 = Sunday.
  maintenance_window {
    day_of_week  = 0
    start_hour   = 7
    start_minute = 0
  }

  delegated_subnet_id           = azurerm_subnet.db.id
  private_dns_zone_id           = azurerm_private_dns_zone.postgres.id
  public_network_access_enabled = false

  authentication {
    active_directory_auth_enabled = true
    password_auth_enabled         = false # no database passwords at all in prod
    tenant_id                     = data.azurerm_client_config.me.tenant_id
  }

  lifecycle {
    ignore_changes = [zone]
  }
  depends_on = [
    azurerm_private_dns_zone_virtual_network_link.postgres,
    azurerm_subnet_network_security_group_association.db,
  ]
  tags = local.tags
}

resource "azurerm_postgresql_flexible_server_active_directory_administrator" "bj" {
  server_name         = azurerm_postgresql_flexible_server.main.name
  resource_group_name = azurerm_resource_group.main.name
  tenant_id           = data.azurerm_client_config.me.tenant_id
  object_id           = var.entra_admin_object_id
  principal_name      = var.entra_admin_upn
  principal_type      = "User"
  lifecycle {
    replace_triggered_by = [azurerm_postgresql_flexible_server.main.id] # a rebuilt server needs its admin again
  }
}

# Same extensions and preload as dev (migrations then CREATE EXTENSION them).
resource "azurerm_postgresql_flexible_server_configuration" "extensions" {
  name      = "azure.extensions"
  server_id = azurerm_postgresql_flexible_server.main.id
  value     = "VECTOR,AGE,PG_TRGM,FUZZYSTRMATCH,UNACCENT,CITEXT,BTREE_GIST,PGCRYPTO,UUID-OSSP,PG_CRON"
}
resource "azurerm_postgresql_flexible_server_configuration" "preload" {
  name       = "shared_preload_libraries"
  server_id  = azurerm_postgresql_flexible_server.main.id
  value      = "age,pg_cron,pg_stat_statements"
  depends_on = [azurerm_postgresql_flexible_server_configuration.extensions]
}
resource "azurerm_postgresql_flexible_server_configuration" "cron_db" {
  name       = "cron.database_name"
  server_id  = azurerm_postgresql_flexible_server.main.id
  value      = "nala"
  depends_on = [azurerm_postgresql_flexible_server_configuration.preload]
}

resource "azurerm_postgresql_flexible_server_database" "nala" {
  name      = "nala"
  server_id = azurerm_postgresql_flexible_server.main.id
  charset   = "UTF8"
  collation = "en_US.utf8"
}

# ---------- Locks (turn on once prod is verified) ----------
resource "azurerm_management_lock" "db" {
  count      = var.locks_enabled ? 1 : 0
  name       = "no-delete"
  scope      = azurerm_postgresql_flexible_server.main.id
  lock_level = "CanNotDelete"
  notes      = "Production database (Terraform)"
}
resource "azurerm_management_lock" "kv" {
  count      = var.locks_enabled ? 1 : 0
  name       = "no-delete"
  scope      = azurerm_key_vault.main.id
  lock_level = "CanNotDelete"
  notes      = "Production secrets (Terraform)"
}
