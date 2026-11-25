output "resource_group" { value = azurerm_resource_group.main.name }
output "postgres_host" { value = azurerm_postgresql_flexible_server.main.fqdn }
output "postgres_database" { value = azurerm_postgresql_flexible_server_database.nala.name }
output "key_vault_name" { value = azurerm_key_vault.main.name }
output "data_storage_account" { value = azurerm_storage_account.data.name }
output "psql_connect_entra" {
  description = "Connect as yourself with an Entra token (no password)"
  value       = "PGPASSWORD=$(az account get-access-token --resource-type oss-rdbms --query accessToken -o tsv) psql \"host=${azurerm_postgresql_flexible_server.main.fqdn} dbname=nala user=${var.entra_admin_upn} sslmode=require\""
}
