# ---------- Availability check: Azure calls https://yachtpedigree.com/healthz every 15 minutes from 2 US locations ----------
# and emails BJ when both fail. Turned on once the real app (which has /healthz) runs on the domain.
locals {
  availability_on = var.custom_domains_enabled && var.web_health_path != "" && length(var.budget_alert_emails) > 0
}

resource "azurerm_application_insights" "main" {
  name                 = "appi-${local.base}"
  location             = azurerm_resource_group.main.location
  resource_group_name  = azurerm_resource_group.main.name
  workspace_id         = azurerm_log_analytics_workspace.main.id
  application_type     = "web"
  daily_data_cap_in_gb = 0.1
  tags                 = local.tags
}

resource "azurerm_monitor_action_group" "bj" {
  count               = length(var.budget_alert_emails) > 0 ? 1 : 0
  name                = "ag-${local.base}"
  resource_group_name = azurerm_resource_group.main.name
  short_name          = "nala-prod"
  dynamic "email_receiver" {
    for_each = var.budget_alert_emails
    content {
      name                    = "email-${email_receiver.key}"
      email_address           = email_receiver.value
      use_common_alert_schema = true
    }
  }
  tags = local.tags
}

resource "azurerm_application_insights_standard_web_test" "healthz" {
  count                   = local.availability_on ? 1 : 0
  name                    = "healthz-${local.base}"
  location                = azurerm_resource_group.main.location
  resource_group_name     = azurerm_resource_group.main.name
  application_insights_id = azurerm_application_insights.main.id
  frequency               = 900
  timeout                 = 60 # allows for a cold start after scale-to-zero
  retry_enabled           = true
  geo_locations           = ["us-il-ch1-azr", "us-tx-sn1-azr"] # Chicago, San Antonio
  request {
    url = "https://${var.domain}${var.web_health_path}"
  }
  validation_rules {
    expected_status_code        = 200
    ssl_check_enabled           = true
    ssl_cert_remaining_lifetime = 7 # also warns if the certificate stops renewing
  }
  tags = local.tags
}

resource "azurerm_monitor_metric_alert" "healthz" {
  count               = local.availability_on ? 1 : 0
  name                = "site-down-${local.base}"
  resource_group_name = azurerm_resource_group.main.name
  scopes              = [azurerm_application_insights_standard_web_test.healthz[0].id, azurerm_application_insights.main.id]
  description         = "yachtpedigree.com/healthz failed from both test locations"
  severity            = 1
  frequency           = "PT5M"
  window_size         = "PT15M"
  application_insights_web_test_location_availability_criteria {
    web_test_id           = azurerm_application_insights_standard_web_test.healthz[0].id
    component_id          = azurerm_application_insights.main.id
    failed_location_count = 2
  }
  action {
    action_group_id = azurerm_monitor_action_group.bj[0].id
  }
  tags = local.tags
}
