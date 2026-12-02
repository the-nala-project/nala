variable "subscription_id" { type = string }
variable "location" {
  type    = string
  default = "centralus"
}
variable "name" {
  type        = string
  default     = "nala-live"
  description = "Base name for every resource"
}
variable "suffix" {
  type        = string
  description = "Short lowercase suffix for globally unique names (storage, database); up.sh generates it once"
}
variable "domain" {
  type    = string
  default = "yachtpedigree.com"
}
variable "admin_ips" {
  type        = list(string)
  default     = []
  description = "Not used (the database is open to all addresses since 2026-11-30); kept so old tfvars still work"
}
variable "web_image" {
  type    = string
  default = "ghcr.io/the-nala-project/nala-web:27bc8662b3f36e86019e9e4a590a50e95befde6d" # revision --0000003's software
}
variable "db_admin_password" {
  type      = string
  sensitive = true
}
variable "db_app_password" {
  type      = string
  sensitive = true
}
variable "stripe_secret_key" {
  type      = string
  default   = ""
  sensitive = true
}
variable "stripe_webhook_secret" {
  type      = string
  default   = ""
  sensitive = true
}
variable "stripe_live" {
  type        = bool
  default     = false
  description = "Live payments: sets NALA_STRIPE_LIVE=1 (the app refuses an sk_live_ key without it). up.sh sets it when .env.live has a live key"
}
variable "custom_domains_enabled" {
  type        = bool
  default     = false
  description = "Bind yachtpedigree.com + www (only after the Cloudflare records point at this environment; up.sh checks)"
}
variable "entra_admin_object_id" {
  type    = string
  default = ""
}
variable "entra_admin_upn" {
  type    = string
  default = ""
}

variable "email_provider" {
  type        = string
  default     = ""
  description = "Sign-in email service: resend or postmark (empty = sign-in stays closed). up.sh reads NALA_EMAIL_PROVIDER from .env.live"
}
variable "email_key" {
  type      = string
  default   = ""
  sensitive = true
}
variable "email_from" {
  type    = string
  default = ""
}

variable "curators_url" {
  type    = string
  default = ""
}
