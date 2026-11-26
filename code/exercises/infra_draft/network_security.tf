# DRAFT (Nov 26, 2026), written in the tutor session for BJ. NOT part of infra/ yet, never applied.
# Goal: the web tier is the only public door; PostgreSQL has no public access and is reachable only
# from the web tier (snet-apps) or the admin jump host (snet-admin).
# Drop this file into infra/envs/dev/ ONLY together with the main.tf edits listed in README.md.
#
#   Internet ──443──▶ Container Apps env (snet-apps, axum later) ──5432──▶ private endpoint (snet-pe) ──▶ PostgreSQL
#   Your Mac ──22 (your IP only)──▶ jump host (snet-admin) ──5432──▶ private endpoint (snet-pe)

# ---------- Variables ----------
variable "jumpbox_enabled" {
  type        = bool
  default     = false
  description = "Create the admin jump host (about $4-8/month while it exists). Off by default"
}

variable "jumpbox_ssh_public_key" {
  type        = string
  default     = ""
  description = "Your SSH PUBLIC key (contents of ~/.ssh/id_ed25519.pub). Never the private key"
}

locals {
  apps_prefix  = azurerm_subnet.apps.address_prefixes[0]
  admin_prefix = azurerm_subnet.admin.address_prefixes[0]
}

# ---------- Admin subnet for the jump host ----------
resource "azurerm_subnet" "admin" {
  name                 = "snet-admin"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = ["10.40.3.0/27"]
}

# ---------- Private DNS: the server's normal name resolves to a private 10.40.2.x address inside the VNet ----------
resource "azurerm_private_dns_zone" "postgres" {
  name                = "privatelink.postgres.database.azure.com"
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "postgres" {
  name                 = "link-${local.base}"
  private_dns_zone_id  = azurerm_private_dns_zone.postgres.id
  virtual_network_id   = azurerm_virtual_network.main.id
  registration_enabled = false
  tags                 = local.tags
}

# ---------- Private endpoint for PostgreSQL (in East US 2; the server stays in Central US) ----------
resource "azurerm_private_endpoint" "postgres" {
  name                = "pe-psql-${local.base}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  subnet_id           = azurerm_subnet.private_endpoints.id

  private_service_connection {
    name                           = "psc-psql-${local.base}"
    private_connection_resource_id = azurerm_postgresql_flexible_server.main.id
    subresource_names              = ["postgresqlServer"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "postgres"
    private_dns_zone_ids = [azurerm_private_dns_zone.postgres.id]
  }
  tags = local.tags
}

# ---------- NSG on snet-pe: port 5432 only from the web tier and the admin subnet ----------
# Needs private_endpoint_network_policies = "Enabled" on snet-pe (README edit 2), or Azure ignores these rules.
resource "azurerm_network_security_group" "pe" {
  name                = "nsg-pe-${local.base}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.tags

  security_rule {
    name                       = "allow-postgres-from-apps"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_address_prefix      = local.apps_prefix
    source_port_range          = "*"
    destination_address_prefix = "*"
    destination_port_range     = "5432"
  }

  security_rule {
    name                       = "allow-postgres-from-admin"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_address_prefix      = local.admin_prefix
    source_port_range          = "*"
    destination_address_prefix = "*"
    destination_port_range     = "5432"
  }

  security_rule {
    name                       = "deny-everything-else"
    priority                   = 4096
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_address_prefix      = "*"
    source_port_range          = "*"
    destination_address_prefix = "*"
    destination_port_range     = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "pe" {
  subnet_id                 = azurerm_subnet.private_endpoints.id
  network_security_group_id = azurerm_network_security_group.pe.id
}

# ---------- NSG on snet-apps: the public door is HTTPS (and HTTP, which redirects) only ----------
resource "azurerm_network_security_group" "apps" {
  name                = "nsg-apps-${local.base}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.tags

  security_rule {
    name                       = "allow-web-from-internet"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_address_prefix      = "Internet"
    source_port_range          = "*"
    destination_address_prefix = "*"
    destination_port_ranges    = ["80", "443"]
  }
  # Azure's default rules still allow VNet and load-balancer traffic and deny all other inbound.
}

resource "azurerm_subnet_network_security_group_association" "apps" {
  subnet_id                 = azurerm_subnet.apps.id
  network_security_group_id = azurerm_network_security_group.apps.id
}

# ---------- The web tier: Container Apps environment in snet-apps (scales to zero) ----------
# Needs the Microsoft.App/environments delegation on snet-apps (README edit 3).
resource "azurerm_container_app_environment" "main" {
  name                     = "cae-${local.base}"
  location                 = azurerm_resource_group.main.location
  resource_group_name      = azurerm_resource_group.main.name
  infrastructure_subnet_id = azurerm_subnet.apps.id

  workload_profile {
    name                  = "Consumption"
    workload_profile_type = "Consumption"
  }
  tags = local.tags
}

# Placeholder web app (Microsoft's hello-world image) until the axum console exists.
resource "azurerm_container_app" "web" {
  name                         = "ca-web-${local.base}"
  container_app_environment_id = azurerm_container_app_environment.main.id
  resource_group_name          = azurerm_resource_group.main.name
  revision_mode                = "Single"
  workload_profile_name        = "Consumption"

  identity {
    type = "SystemAssigned" # later: an Entra login on PostgreSQL for this identity, no DB password
  }

  template {
    min_replicas = 0 # scale to zero = $0 when nobody visits
    max_replicas = 1
    container {
      name   = "web"
      image  = "mcr.microsoft.com/k8se/quickstart:latest"
      cpu    = 0.25
      memory = "0.5Gi"
    }
  }

  ingress {
    external_enabled           = true
    target_port                = 80
    allow_insecure_connections = false # HTTPS only; Azure supplies the certificate
    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }
  tags = local.tags
}

# ---------- Admin jump host (optional): SSH from your IP only, keys only, shuts down every evening ----------
resource "azurerm_public_ip" "jump" {
  count               = var.jumpbox_enabled ? 1 : 0
  name                = "pip-jump-${local.base}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = local.tags
}

resource "azurerm_network_security_group" "admin" {
  name                = "nsg-admin-${local.base}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.tags

  security_rule {
    name                       = "allow-ssh-from-admin-ips"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_address_prefixes    = var.admin_ip_addresses
    source_port_range          = "*"
    destination_address_prefix = "*"
    destination_port_range     = "22"
  }
}

resource "azurerm_subnet_network_security_group_association" "admin" {
  subnet_id                 = azurerm_subnet.admin.id
  network_security_group_id = azurerm_network_security_group.admin.id
}

resource "azurerm_network_interface" "jump" {
  count               = var.jumpbox_enabled ? 1 : 0
  name                = "nic-jump-${local.base}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name

  ip_configuration {
    name                          = "ipconfig"
    subnet_id                     = azurerm_subnet.admin.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.jump[0].id
  }
  tags = local.tags
}

resource "azurerm_linux_virtual_machine" "jump" {
  count                           = var.jumpbox_enabled ? 1 : 0
  name                            = "vm-jump-${local.base}"
  location                        = azurerm_resource_group.main.location
  resource_group_name             = azurerm_resource_group.main.name
  size                            = "Standard_B1ls" # smallest Linux size
  admin_username                  = "nala"
  disable_password_authentication = true
  network_interface_ids           = [azurerm_network_interface.jump[0].id]

  admin_ssh_key {
    username   = "nala"
    public_key = var.jumpbox_ssh_public_key
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }
  tags = local.tags
}

resource "azurerm_dev_test_global_vm_shutdown_schedule" "jump" {
  count                 = var.jumpbox_enabled ? 1 : 0
  virtual_machine_id    = azurerm_linux_virtual_machine.jump[0].id
  location              = azurerm_resource_group.main.location
  enabled               = true
  daily_recurrence_time = "1900"
  timezone              = "Eastern Standard Time"
  notification_settings {
    enabled = false
  }
}

# ---------- Outputs ----------
output "web_url" {
  value = "https://${azurerm_container_app.web.ingress[0].fqdn}"
}

output "jump_ssh_tunnel" {
  description = "Opens localhost:5432 to PostgreSQL through the jump host"
  value       = var.jumpbox_enabled ? "ssh -N -L 5432:${azurerm_postgresql_flexible_server.main.fqdn}:5432 nala@${azurerm_public_ip.jump[0].ip_address}" : "jump host is off (set jumpbox_enabled = true)"
}
