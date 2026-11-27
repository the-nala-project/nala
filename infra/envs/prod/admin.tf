# ---------- Jump host: the only way in to the private database for BJ (SSH tunnel). Off unless jumpbox_enabled ----------
# The public IP exists only while BJ needs it (infra/envs/prod/jump.sh up / down): billed by the hour.
# (Azure retired the old "dynamic" Basic IPs, so on-demand is how a Standard IP stops costing money.)
resource "azurerm_public_ip" "jump" {
  count               = var.jumpbox_enabled && var.jumpbox_public_ip ? 1 : 0
  name                = "pip-jump-${local.base}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = local.tags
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
    public_ip_address_id          = var.jumpbox_ip_attached ? one(azurerm_public_ip.jump[*].id) : null
  }
  tags = local.tags
}

resource "azurerm_linux_virtual_machine" "jump" {
  count                           = var.jumpbox_enabled ? 1 : 0
  name                            = "vm-jump-${local.base}"
  location                        = azurerm_resource_group.main.location
  resource_group_name             = azurerm_resource_group.main.name
  size                            = var.jumpbox_size
  admin_username                  = "nala"
  disable_password_authentication = true # SSH key only
  network_interface_ids           = [azurerm_network_interface.jump[0].id]
  admin_ssh_key {
    username   = "nala"
    public_key = file(pathexpand(var.jumpbox_ssh_public_key_file))
  }
  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
    disk_size_gb         = 30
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
  notification_settings { enabled = false }
}
