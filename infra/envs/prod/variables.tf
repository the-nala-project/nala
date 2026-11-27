variable "subscription_id" { type = string }
variable "location" {
  type    = string
  default = "centralus" # everything in one region (BJ); dev's PostgreSQL already runs here
}
variable "name_suffix" {
  type        = string
  description = "Short lowercase suffix for globally unique names (dev uses csn8)"
}
variable "domain" {
  type    = string
  default = "yachtpedigree.com"
}
variable "admin_ip_addresses" {
  type        = list(string)
  description = "BJ's home IPv4 address(es): SSH to the jump host and Key Vault from the Mac"
}
variable "entra_admin_object_id" { type = string }
variable "entra_admin_upn" { type = string }

variable "web_image" {
  type        = string
  default     = "mcr.microsoft.com/k8se/quickstart:latest" # placeholder page until a public Nala image exists
  description = "Public image for the web app, e.g. ghcr.io/the-nala-project/nala-web:<git sha>"
}
variable "web_port" {
  type    = number
  default = 80
}

variable "custom_domains_enabled" {
  type        = bool
  default     = false
  description = "Step 2: set true AFTER the DNS records (output dns_records) exist at Cloudflare"
}

variable "jumpbox_enabled" {
  type    = bool
  default = false
}
variable "jumpbox_ssh_public_key_file" {
  type        = string
  default     = "~/.ssh/nala_prod_jump.pub"
  description = "Path to BJ's SSH PUBLIC key (never the private key)"
}
variable "jumpbox_size" {
  type    = string
  default = "Standard_B2ats_v2" # smallest size Central US offers this subscription (B1ls is not listed)
}

variable "budget_amount" {
  type    = number
  default = 50
}
variable "budget_alert_emails" {
  type    = list(string)
  default = []
}
variable "locks_enabled" {
  type        = bool
  default     = false
  description = "CanNotDelete locks on the database and Key Vault. Turn on once prod is verified"
}
variable "storage_admin_ip_access" {
  type        = bool
  default     = true
  description = "Let BJ's home IP reach blob storage (uploading bronze_local). False = private endpoint only"
}
variable "stripe_secrets_enabled" {
  type        = bool
  default     = false
  description = "Hand STRIPE_SECRET_KEY / STRIPE_WEBHOOK_SECRET from Key Vault to the app. Only after BJ has stored them"
}
variable "web_health_path" {
  type        = string
  default     = ""
  description = "Health check path once the real app runs (/healthz). Empty for the placeholder"
}
variable "pg_geo_backup" {
  type        = bool
  default     = false # BJ chose same-region backups (Nov 27)
  description = "Geo-redundant PostgreSQL backups. Can only be set when the server is created (changing it rebuilds the server)"
}
variable "backup_image" {
  type        = string
  default     = ""
  description = "Public pg_dump job image, e.g. ghcr.io/the-nala-project/nala-pgdump:<git sha>. Empty = job not created yet"
}
variable "jumpbox_public_ip" {
  type        = bool
  default     = false
  description = "Give the jump host a public IP. Normally false; jump.sh up turns it on for a session"
}
variable "jumpbox_ip_attached" {
  type        = bool
  default     = true
  description = "Internal step for jump.sh down: Azure refuses to delete an IP still attached, so detach first"
}
