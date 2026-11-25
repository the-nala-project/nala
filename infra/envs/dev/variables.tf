variable "subscription_id" {
  type        = string
  description = "Azure subscription ID (Azure subscription 1)"
}
variable "location" {
  type    = string
  default = "eastus2"
}
variable "env" {
  type    = string
  default = "dev"
}
variable "name_suffix" {
  type        = string
  description = "Short random lowercase suffix for globally unique names (e.g. 'k7q2')"
}
variable "admin_ip_addresses" {
  type        = list(string)
  description = "Public IPv4 addresses allowed to reach PostgreSQL directly (your home IP). Find it with: curl -s ifconfig.me"
  default     = []
}
variable "entra_admin_object_id" {
  type        = string
  description = "Object ID of the Entra user who administers PostgreSQL (az ad signed-in-user show --query id -o tsv)"
}
variable "entra_admin_upn" {
  type        = string
  description = "Sign-in name of that user as Entra shows it (az ad signed-in-user show --query userPrincipalName -o tsv)"
}
variable "postgres_version" {
  type    = string
  default = "16" # 16 has the broadest extension support on Azure today (pgvector, AGE, azure_ai)
}
variable "db_password_version" {
  type        = number
  default     = 1
  description = "Bump to rotate the generated admin password"
}
variable "postgres_location" {
  type        = string
  default     = "centralus"
  description = "Region for PostgreSQL only. East US 2 refused the free B1ms size on Nov 25 (SkuNotAvailable)"
}
variable "postgres_zone" {
  type        = string
  default     = "1"
  description = "Availability zone for PostgreSQL; must be one where B1ms is offered (az postgres flexible-server list-skus -l <region>)"
}
