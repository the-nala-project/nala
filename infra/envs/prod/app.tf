# ---------- Logs: one workspace, capped at 0.1 GB a day (well inside the 5 GB/month free allowance) ----------
resource "azurerm_log_analytics_workspace" "main" {
  name                = "log-${local.base}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  daily_quota_gb      = 0.1
  tags                = local.tags
}

resource "azurerm_monitor_diagnostic_setting" "kv" {
  depends_on                 = [azurerm_resource_provider_registration.insights]
  name                       = "to-log"
  target_resource_id         = azurerm_key_vault.main.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.main.id
  enabled_log { category_group = "audit" } # who read or changed which secret
}
resource "azurerm_monitor_diagnostic_setting" "pg" {
  depends_on                 = [azurerm_resource_provider_registration.insights]
  name                       = "to-log"
  target_resource_id         = azurerm_postgresql_flexible_server.main.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.main.id
  enabled_log { category = "PostgreSQLLogs" }
}
resource "azurerm_monitor_diagnostic_setting" "blob" {
  depends_on                 = [azurerm_resource_provider_registration.insights]
  name                       = "to-log"
  target_resource_id         = "${azurerm_storage_account.data.id}/blobServices/default"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.main.id
  enabled_log { category_group = "audit" }
}

# ---------- Image registry (Basic). The app pulls with its identity; no registry passwords ----------
resource "azurerm_container_registry" "main" {
  name                = "crnalaprod${var.name_suffix}"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  sku                 = "Basic"
  admin_enabled       = false
  tags                = local.tags
}
resource "azurerm_role_assignment" "web_acr" {
  scope                = azurerm_container_registry.main.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_user_assigned_identity.web.principal_id
}

locals {
  stripe_secrets = { STRIPE_SECRET_KEY = "stripe-secret-key", STRIPE_WEBHOOK_SECRET = "stripe-webhook-secret" }
}

# ---------- Web tier: Container Apps environment in snet-apps, public HTTPS ingress, scales to zero ----------
resource "azurerm_container_app_environment" "main" {
  name                               = "cae-${local.base}"
  location                           = azurerm_resource_group.main.location
  resource_group_name                = azurerm_resource_group.main.name
  infrastructure_subnet_id           = azurerm_subnet.apps.id
  infrastructure_resource_group_name = "rg-${local.base}-cae-infra" # Azure-managed; holds the public IP/load balancer
  internal_load_balancer_enabled     = false
  log_analytics_workspace_id         = azurerm_log_analytics_workspace.main.id
  logs_destination                   = "log-analytics"
  workload_profile {
    name                  = "Consumption"
    workload_profile_type = "Consumption"
  }
  depends_on = [azurerm_subnet_network_security_group_association.apps]
  tags       = local.tags
}

resource "azurerm_container_app" "web" {
  name                         = "ca-web-${local.base}"
  container_app_environment_id = azurerm_container_app_environment.main.id
  resource_group_name          = azurerm_resource_group.main.name
  revision_mode                = "Single"
  workload_profile_name        = "Consumption"

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.web.id]
  }
  registry {
    server   = azurerm_container_registry.main.login_server
    identity = azurerm_user_assigned_identity.web.id
  }

  template {
    min_replicas = 0 # $0 compute while nobody visits (first visit after a quiet spell waits a few seconds)
    max_replicas = 2
    container {
      name   = "web"
      image  = var.web_image
      cpu    = 0.25
      memory = "0.5Gi"
      env {
        name  = "NALA_PUBLIC_URL"
        value = "https://${var.domain}"
      }
      env {
        name  = "AZURE_CLIENT_ID" # tells the app which identity to sign in as
        value = azurerm_user_assigned_identity.web.client_id
      }
      env {
        name  = "PGHOST"
        value = azurerm_postgresql_flexible_server.main.fqdn
      }
      env {
        name  = "PGDATABASE"
        value = "nala"
      }
      env {
        name  = "PGUSER" # the app's PostgreSQL role = its identity's name (created with pgaadauth_create_principal)
        value = azurerm_user_assigned_identity.web.name
      }
      env {
        name  = "PORT" # the app listens on 0.0.0.0:$PORT
        value = tostring(var.web_port)
      }
      env {
        name  = "NALA_PUBLIC" # public read-only mode: curator routes off
        value = "1"
      }
      dynamic "liveness_probe" {
        for_each = var.web_health_path == "" ? [] : [1]
        content {
          transport = "HTTP"
          port      = var.web_port
          path      = var.web_health_path
        }
      }
      dynamic "readiness_probe" {
        for_each = var.web_health_path == "" ? [] : [1]
        content {
          transport = "HTTP"
          port      = var.web_port
          path      = var.web_health_path
        }
      }
      dynamic "env" {
        for_each = var.stripe_secrets_enabled ? local.stripe_secrets : {}
        content {
          name        = env.key
          secret_name = env.value
        }
      }
    }
  }

  # Stripe keys: read by the platform from Key Vault with the app's identity. The values are put in Key Vault by BJ
  # (az keyvault secret set ... from his IP), never in Terraform or the repo. Off until those secrets exist.
  dynamic "secret" {
    for_each = var.stripe_secrets_enabled ? local.stripe_secrets : {}
    content {
      name                = secret.value
      key_vault_secret_id = "${azurerm_key_vault.main.vault_uri}secrets/${secret.value}"
      identity            = azurerm_user_assigned_identity.web.id
    }
  }

  ingress {
    external_enabled           = true
    target_port                = var.web_port
    allow_insecure_connections = false # HTTP is redirected to HTTPS
    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }
  depends_on = [azurerm_role_assignment.web_acr, azurerm_role_assignment.web_kv]
  tags       = local.tags
}

# ---------- Custom domain yachtpedigree.com + www, free Azure-managed certificates (step 2) ----------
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
  lifecycle {
    # Azure fills these in when it binds the managed certificate.
    ignore_changes = [certificate_binding_type, container_app_environment_certificate_id]
  }
}

resource "azurerm_container_app_environment_managed_certificate" "web" {
  for_each                     = local.hostnames
  name                         = "mc-${each.key}"
  container_app_environment_id = azurerm_container_app_environment.main.id
  subject_name                 = each.value.name
  domain_control_validation    = each.value.validation
  depends_on                   = [azurerm_container_app_custom_domain.web]
}

# ---------- Budget for the prod resource group ----------
resource "azurerm_consumption_budget_resource_group" "prod" {
  count             = length(var.budget_alert_emails) > 0 ? 1 : 0
  name              = "budget-${local.base}"
  resource_group_id = azurerm_resource_group.main.id
  amount            = var.budget_amount
  time_grain        = "Monthly"
  time_period { start_date = "2026-11-01T00:00:00Z" }
  notification {
    enabled        = true
    operator       = "GreaterThan"
    threshold      = 80
    threshold_type = "Actual"
    contact_emails = var.budget_alert_emails
  }
  notification {
    enabled        = true
    operator       = "GreaterThan"
    threshold      = 100
    threshold_type = "Forecasted"
    contact_emails = var.budget_alert_emails
  }
  lifecycle { ignore_changes = [time_period] }
}

# Diagnostic settings need Microsoft.Insights registered on the subscription (the provider list above didn't do it).
resource "azurerm_resource_provider_registration" "insights" {
  name = "Microsoft.Insights"
}
