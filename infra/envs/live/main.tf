# Deliberately simple (BJ 2026-11-30: ease of use over strict security, moderate safeguards):
#   * PostgreSQL with a public endpoint open to all addresses, TLS required, long random passwords.
#     Password AND Entra sign-in both on (BJ); the app and scripts use passwords. No VNet, no jump host. The app has its own limited login (nala_web).
#   * Container Apps (no VNet), secrets stored as Container App secrets.
#   * Storage for the bronze files, protected from deletion (prevent_destroy). Nothing else needs preserving.
locals {
  tags  = { project = "nala", env = "live", managed_by = "terraform" }
  db_fq = "psql-${var.name}-${var.suffix}"
}

resource "azurerm_resource_group" "main" {
  name     = "rg-${var.name}"
  location = var.location
  tags     = local.tags
}

# ---------------- Bronze files (the only data that is kept between rebuilds) ----------------
resource "azurerm_storage_account" "bronze" {
  name                            = "stnalalive${var.suffix}"
  resource_group_name             = azurerm_resource_group.main.name
  location                        = azurerm_resource_group.main.location
  account_tier                    = "Standard"
  account_replication_type        = "GRS" # a copy in a second region
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  blob_properties {
    versioning_enabled = true
    delete_retention_policy { days = 30 }
    container_delete_retention_policy { days = 30 }
  }
  lifecycle { prevent_destroy = true }
  tags = local.tags
}
resource "azurerm_storage_container" "bronze" {
  name                  = "bronze"
  storage_account_id    = azurerm_storage_account.bronze.id
  container_access_type = "private"
  lifecycle { prevent_destroy = true }
}
resource "azurerm_storage_container" "backups" {
  name                  = "backups"
  storage_account_id    = azurerm_storage_account.bronze.id
  container_access_type = "private"
}

# ---------------- PostgreSQL 16 ----------------
resource "azurerm_postgresql_flexible_server" "main" {
  name                          = local.db_fq
  resource_group_name           = azurerm_resource_group.main.name
  location                      = azurerm_resource_group.main.location
  version                       = "16"
  sku_name                      = "B_Standard_B1ms" # smallest size, cheapest (BJ Dec 27 2026: B2s was for the December releases)
  storage_mb                    = 32768
  backup_retention_days         = 35 # point-in-time restore, last 5 weeks
  public_network_access_enabled = true
  administrator_login           = "nalaadmin"
  administrator_password        = var.db_admin_password
  authentication { # both (BJ): passwords are what the app and scripts use; Entra is a second way in for BJ
    password_auth_enabled         = true
    active_directory_auth_enabled = true
    tenant_id                     = data.azurerm_client_config.me.tenant_id
  }
  lifecycle {
    ignore_changes  = [zone]
    prevent_destroy = true # BJ Nov 30: a Terraform apply must never destroy the loaded database (it happened on old prod)
  }
  tags = local.tags
}
data "azurerm_client_config" "me" {}
resource "azurerm_postgresql_flexible_server_active_directory_administrator" "bj" {
  count               = var.entra_admin_object_id == "" ? 0 : 1
  server_name         = azurerm_postgresql_flexible_server.main.name
  resource_group_name = azurerm_resource_group.main.name
  tenant_id           = data.azurerm_client_config.me.tenant_id
  object_id           = var.entra_admin_object_id
  principal_name      = var.entra_admin_upn
  principal_type      = "User"
}
resource "azurerm_postgresql_flexible_server_firewall_rule" "all" {
  # BJ 2026-11-30: open to every address (his IP changes); protection = TLS (required) + long random passwords
  name             = "allow-all"
  server_id        = azurerm_postgresql_flexible_server.main.id
  start_ip_address = "0.0.0.0"
  end_ip_address   = "255.255.255.255"
}
resource "azurerm_postgresql_flexible_server_configuration" "extensions" {
  name      = "azure.extensions"
  server_id = azurerm_postgresql_flexible_server.main.id
  value     = "VECTOR,AGE,PG_TRGM,FUZZYSTRMATCH,UNACCENT,CITEXT,BTREE_GIST,PGCRYPTO,UUID-OSSP,PG_CRON,PG_STAT_STATEMENTS"
}
# BJ Dec 31 2026: sorts spilled 3.2 GB to disk at 4 MB; 16 MB (in kB), no restart needed (data/curation/db_settings_live.sh set it first)
resource "azurerm_postgresql_flexible_server_configuration" "work_mem" {
  name      = "work_mem"
  server_id = azurerm_postgresql_flexible_server.main.id
  value     = "16384"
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
  lifecycle {
    ignore_changes  = all # up.sh may drop and recreate it for a clean data load (REBUILD_DATA=1, in SQL, never Terraform)
    prevent_destroy = true
  }
}

# ---------------- Web app ----------------
resource "azurerm_log_analytics_workspace" "main" {
  name                = "log-${var.name}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  daily_quota_gb      = 0.2
  tags                = local.tags
}
resource "azurerm_container_app_environment" "main" {
  name                       = "cae-${var.name}"
  location                   = azurerm_resource_group.main.location
  resource_group_name        = azurerm_resource_group.main.name
  logs_destination           = "log-analytics" # required with a workspace id since azurerm 5.x
  log_analytics_workspace_id = azurerm_log_analytics_workspace.main.id
  tags                       = local.tags
}

locals {
  app_db_url = "postgres://nala_web:${var.db_app_password}@${azurerm_postgresql_flexible_server.main.fqdn}:5432/nala?sslmode=require"
  stripe = { for k, v in {
    "stripe-secret-key"     = var.stripe_secret_key
    "stripe-webhook-secret" = var.stripe_webhook_secret
  } : k => v if v != "" }
  stripe_env = { "stripe-secret-key" = "STRIPE_SECRET_KEY", "stripe-webhook-secret" = "STRIPE_WEBHOOK_SECRET" }
}

resource "azurerm_container_app" "web" {
  name                         = "ca-web-${var.name}"
  container_app_environment_id = azurerm_container_app_environment.main.id
  resource_group_name          = azurerm_resource_group.main.name
  revision_mode                = "Single"

  secret {
    name  = "database-url"
    value = local.app_db_url
  }
  dynamic "secret" {
    for_each = var.email_key != "" ? { "email-key" = var.email_key } : {}
    content {
      name  = secret.key
      value = secret.value
    }
  }
  dynamic "secret" {
    for_each = local.stripe
    content {
      name  = secret.key
      value = secret.value
    }
  }

  template {
    min_replicas = 0
    max_replicas = 1 # as small as possible (BJ Dec 27 2026: $120 Azure bill)
    container {
      name   = "web"
      image  = var.web_image
      cpu    = 0.25
      memory = "0.5Gi"
      env {
        name        = "DATABASE_URL"
        secret_name = "database-url"
      }
      env {
        name  = "NALA_TOKEN_RENEW_SECS" # the app's Entra token renewal is not used (password sign-in): ~10 years
        value = "315360000"
      }
      env {
        name  = "NALA_PUBLIC"
        value = "1"
      }
      env {
        name  = "NALA_PUBLIC_URL"
        value = "https://${var.domain}"
      }
      env {
        name  = "PORT"
        value = "8080"
      }
      dynamic "env" {
        for_each = local.stripe
        content {
          name        = local.stripe_env[env.key]
          secret_name = env.key
        }
      }
      # sign-in email (mail.rs): only when all three are set in .env.live
      dynamic "env" {
        for_each = var.email_key != "" && var.email_provider != "" && var.email_from != "" ? { k = 1 } : {}
        content {
          name        = "NALA_EMAIL_KEY"
          secret_name = "email-key"
        }
      }
      dynamic "env" {
        for_each = var.email_key != "" && var.email_provider != "" && var.email_from != "" ? { NALA_EMAIL_PROVIDER = var.email_provider, NALA_EMAIL_FROM = var.email_from } : {}
        content {
          name  = env.key
          value = env.value
        }
      }
      # the discreet Curators link in the footer (curators.sh prints the address)
      dynamic "env" {
        for_each = var.curators_url != "" ? { url = var.curators_url } : {}
        content {
          name  = "NALA_CURATORS_URL"
          value = env.value
        }
      }
      dynamic "env" {
        for_each = var.stripe_live ? { live = "1" } : {}
        content {
          name  = "NALA_STRIPE_LIVE"
          value = env.value
        }
      }
      liveness_probe {
        transport = "HTTP"
        port      = 8080
        path      = "/healthz"
      }
      readiness_probe {
        transport = "HTTP"
        port      = 8080
        path      = "/healthz"
      }
    }
  }
  ingress {
    external_enabled           = true
    target_port                = 8080
    allow_insecure_connections = false
    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }
  lifecycle { ignore_changes = [template[0].container[0].image] } # deploy_app.sh changes the image, not Terraform
  tags = local.tags
}

# ---------------- Custom domain (after Cloudflare points here) ----------------
locals {
  hostnames = var.custom_domains_enabled ? {
    apex = { name = var.domain, validation = "HTTP" }
    www  = { name = "www.${var.domain}", validation = "CNAME" }
  } : {}
}
resource "azurerm_container_app_custom_domain" "web" {
  for_each         = local.hostnames
  name             = each.value.name
  container_app_id = azurerm_container_app.web.id
  lifecycle { ignore_changes = [certificate_binding_type, container_app_environment_certificate_id] }
}
resource "azurerm_container_app_environment_managed_certificate" "web" {
  for_each                     = local.hostnames
  name                         = "mc-${each.key}"
  container_app_environment_id = azurerm_container_app_environment.main.id
  subject_name                 = each.value.name
  domain_control_validation    = each.value.validation
  depends_on                   = [azurerm_container_app_custom_domain.web]
}
resource "terraform_data" "bind_cert" {
  for_each         = local.hostnames
  triggers_replace = [azurerm_container_app_environment_managed_certificate.web[each.key].id]
  provisioner "local-exec" {
    command = "az containerapp hostname bind -g ${azurerm_resource_group.main.name} -n ${azurerm_container_app.web.name} --hostname ${each.value.name} --environment ${azurerm_container_app_environment.main.name} --certificate ${azurerm_container_app_environment_managed_certificate.web[each.key].id} -o none || true"
  }
  depends_on = [azurerm_container_app_custom_domain.web]
}
