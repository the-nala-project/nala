output "resource_group" { value = azurerm_resource_group.main.name }
output "web_default_url" { value = "https://${azurerm_container_app.web.ingress[0].fqdn}" }
output "registry" { value = azurerm_container_registry.main.login_server }
output "key_vault" { value = azurerm_key_vault.main.name }
output "storage_account" { value = azurerm_storage_account.data.name }
output "postgres_host" {
  description = "Resolves only inside the VNet"
  value       = azurerm_postgresql_flexible_server.main.fqdn
}
output "web_identity_name" {
  description = "PostgreSQL role name to create for the app (pgaadauth_create_principal), with BJ's OK"
  value       = azurerm_user_assigned_identity.web.name
}

output "dns_records" {
  description = "Add these at Cloudflare, DNS only (grey cloud, NOT proxied), then set custom_domains_enabled = true"
  value = {
    "A     ${var.domain}"           = azurerm_container_app_environment.main.static_ip_address
    "TXT   asuid.${var.domain}"     = nonsensitive(azurerm_container_app.web.custom_domain_verification_id) # public in DNS anyway
    "CNAME www.${var.domain}"       = azurerm_container_app.web.ingress[0].fqdn
    "TXT   asuid.www.${var.domain}" = nonsensitive(azurerm_container_app.web.custom_domain_verification_id) # public in DNS anyway
  }
}

output "jump_ssh_tunnel" {
  description = "Opens localhost:5432 on the Mac to the private database"
  value       = var.jumpbox_enabled ? "ssh -N -L 5432:${azurerm_postgresql_flexible_server.main.fqdn}:5432 nala@${azurerm_public_ip.jump[0].ip_address}" : "jump host is off (jumpbox_enabled = false)"
}

output "jump_public_ip" {
  value = var.jumpbox_enabled ? azurerm_public_ip.jump[0].ip_address : ""
}
