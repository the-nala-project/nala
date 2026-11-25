locals {
  base = "nala-${var.env}"
  tags = { project = "nala", env = var.env, managed_by = "terraform" }
}

data "azurerm_client_config" "me" {}

# ---------- Resource group (≈ OCI compartment) ----------
resource "azurerm_resource_group" "main" {
  name     = "rg-${local.base}"
  location = var.location
  tags     = local.tags
}

# ---------- Network (≈ OCI VCN + subnets). Free; used later for apps and private endpoints ----------
resource "azurerm_virtual_network" "main" {
  name                = "vnet-${local.base}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  address_space       = ["10.40.0.0/16"]
  tags                = local.tags
}

resource "azurerm_subnet" "apps" {
  name                 = "snet-apps" # Container Apps environment (phase 2)
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = ["10.40.0.0/23"]
}

resource "azurerm_subnet" "private_endpoints" {
  name                 = "snet-pe" # private endpoints for DB / storage / Key Vault (phase 2)
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = ["10.40.2.0/24"]
}

# ---------- Secrets: Key Vault (≈ OCI Vault) ----------
resource "azurerm_key_vault" "main" {
  name                       = "kv-${local.base}-${var.name_suffix}"
  location                   = azurerm_resource_group.main.location
  resource_group_name        = azurerm_resource_group.main.name
  tenant_id                  = data.azurerm_client_config.me.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  soft_delete_retention_days = 7
  purge_protection_enabled   = false
  tags                       = local.tags
}

resource "azurerm_role_assignment" "me_kv_secrets" {
  scope                = azurerm_key_vault.main.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.me.object_id
}

# ---------- Bronze / silver object storage (≈ OCI Object Storage buckets) ----------
resource "azurerm_storage_account" "data" {
  name                            = "stnala${var.env}${var.name_suffix}"
  resource_group_name             = azurerm_resource_group.main.name
  location                        = azurerm_resource_group.main.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  shared_access_key_enabled       = false
  allow_nested_items_to_be_public = false
  blob_properties {
    versioning_enabled = true # bronze is immutable in spirit; versions keep every re-fetch
    delete_retention_policy { days = 30 }
  }
  tags = local.tags
}

resource "azurerm_role_assignment" "me_blob" {
  scope                = azurerm_storage_account.data.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azurerm_client_config.me.object_id
}

resource "azurerm_storage_container" "bronze" {
  name                  = "bronze" # raw sources: lloyds/, press/, brokers/, media/ …
  storage_account_id    = azurerm_storage_account.data.id
  container_access_type = "private"
  depends_on            = [azurerm_role_assignment.me_blob]
}

resource "azurerm_storage_container" "exports" {
  name                  = "exports" # silver/gold extracts, backups of curated data
  storage_account_id    = azurerm_storage_account.data.id
  container_access_type = "private"
  depends_on            = [azurerm_role_assignment.me_blob]
}

resource "azurerm_storage_management_policy" "data" {
  storage_account_id = azurerm_storage_account.data.id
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

# ---------- PostgreSQL Flexible Server (≈ OCI Database with PostgreSQL) ----------
# Admin password is generated in memory (ephemeral), written only to Key Vault and the server
# (write-only arguments). It is never stored in Terraform state or in the repo.
ephemeral "random_password" "db_admin" {
  length           = 32
  special          = true
  override_special = "!#%*-_=+"
}

resource "azurerm_key_vault_secret" "db_admin" {
  name             = "pg-admin-password"
  key_vault_id     = azurerm_key_vault.main.id
  value_wo         = ephemeral.random_password.db_admin.result
  value_wo_version = var.db_password_version
  content_type     = "PostgreSQL admin password (login: nalaadmin)"
  depends_on       = [azurerm_role_assignment.me_kv_secrets]
}

resource "azurerm_postgresql_flexible_server" "main" {
  name                = "psql-${local.base}-${var.name_suffix}-cus" # region tag: the eastus2 name stays reserved after a failed create
  resource_group_name = azurerm_resource_group.main.name
  location            = var.postgres_location # may differ from the RG region (B1ms capacity, Nov 25)
  version             = var.postgres_version

  sku_name     = "B_Standard_B1ms" # free 12 months on the free account (750 hrs/month)
  zone         = var.postgres_zone # East US 2 offers B1ms only in zones 2, 3, 4 (East US 2 refused B1ms in zones 1 and 2 on Nov 25)
  storage_mb   = 32768             # 32 GB, the free amount
  storage_tier = "P4"

  backup_retention_days        = 7
  geo_redundant_backup_enabled = false

  # Phase 1: public endpoint locked to your IP by firewall, TLS required.
  # Phase 2 option: private endpoint in snet-pe (no delegation needed, so no rebuild).
  public_network_access_enabled = true

  authentication {
    active_directory_auth_enabled = true # sign in with your Microsoft account (az login)
    password_auth_enabled         = true # break-glass admin; password lives only in Key Vault
    tenant_id                     = data.azurerm_client_config.me.tenant_id
  }
  administrator_login               = "nalaadmin"
  administrator_password_wo         = ephemeral.random_password.db_admin.result
  administrator_password_wo_version = var.db_password_version

  lifecycle {
    ignore_changes = [zone] # Azure picks the zone; don't fight it
  }
  tags = local.tags
}

resource "azurerm_postgresql_flexible_server_active_directory_administrator" "me" {
  server_name         = azurerm_postgresql_flexible_server.main.name
  resource_group_name = azurerm_resource_group.main.name
  tenant_id           = data.azurerm_client_config.me.tenant_id
  object_id           = var.entra_admin_object_id
  principal_name      = var.entra_admin_upn
  principal_type      = "User"
}

resource "azurerm_postgresql_flexible_server_firewall_rule" "admin" {
  for_each         = toset(var.admin_ip_addresses)
  name             = "admin-${replace(each.value, ".", "-")}"
  server_id        = azurerm_postgresql_flexible_server.main.id
  start_ip_address = each.value
  end_ip_address   = each.value
}

# Allow-list the extensions The Nala Project uses (they are then created with CREATE EXTENSION in migrations).
resource "azurerm_postgresql_flexible_server_configuration" "extensions" {
  name      = "azure.extensions"
  server_id = azurerm_postgresql_flexible_server.main.id
  # vector: embeddings · age: graph · pg_trgm + fuzzystrmatch + unaccent: hull-name matching across renames,
  # syndicated listings and foreign spellings (entity resolution, CURATION_USE_CASES UC-2) · pg_cron: scheduled
  # jobs (collector runs; ageing wood-survey grades to "dated" after 5 years, decision 28)
  value = "VECTOR,AGE,PG_TRGM,FUZZYSTRMATCH,UNACCENT,CITEXT,BTREE_GIST,PGCRYPTO,UUID-OSSP,PG_CRON"
}

# Apache AGE must also be preloaded (server restarts on apply).
resource "azurerm_postgresql_flexible_server_configuration" "preload" {
  name      = "shared_preload_libraries"
  server_id = azurerm_postgresql_flexible_server.main.id
  value     = "age,pg_cron,pg_stat_statements"
}

# pg_cron runs its jobs in the nala database.
resource "azurerm_postgresql_flexible_server_configuration" "cron_db" {
  name      = "cron.database_name"
  server_id = azurerm_postgresql_flexible_server.main.id
  value     = "nala"
}

resource "azurerm_postgresql_flexible_server_database" "nala" {
  name      = "nala"
  server_id = azurerm_postgresql_flexible_server.main.id
  charset   = "UTF8"
  collation = "en_US.utf8"
}
