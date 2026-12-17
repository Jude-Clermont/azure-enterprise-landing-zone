variable "ctx" { type = any }
variable "options" { type = any }
data "azurerm_virtual_network" "hub" {
  name = var.ctx.hub
  resource_group_name = var.ctx.rg
}
locals {
  hub = data.azurerm_virtual_network.hub.id
}
locals {
  suffix = substr(sha256(local.hub),0,14)
  first = replace(local.hub,var.ctx.hub,"spoke-1-${var.ctx.name}")
}
resource "azurerm_storage_account" "demo" {
  name = "st${local.suffix}"
  resource_group_name = var.ctx.rg
  location = var.ctx.location
  account_tier = "Standard"
  account_replication_type = "LRS"
  public_network_access_enabled = false
  shared_access_key_enabled = false
  allow_nested_items_to_be_public = false
  min_tls_version = "TLS1_2"
  tags = var.ctx.tags
}
resource "azurerm_private_endpoint" "blob" {
  name = "pe-blob-${var.ctx.name}"
  resource_group_name = var.ctx.rg
  location = var.ctx.location
  subnet_id = "${local.first}/subnets/workload"
  tags = var.ctx.tags
  private_service_connection {
    name = "blob"
    private_connection_resource_id = azurerm_storage_account.demo.id
    subresource_names = ["blob"]
    is_manual_connection = false
  }
  private_dns_zone_group {
    name = "blob"
    private_dns_zone_ids = ["${split("/providers/",local.hub)[0]}/providers/Microsoft.Network/privateDnsZones/privatelink.blob.core.windows.net"]
  }
}
resource "azurerm_network_interface" "vm" {
  count = try(var.options.ssh_public_key,null)==null ? 0 : 1
  name = "nic-demo-${var.ctx.name}"
  location = var.ctx.location
  resource_group_name = var.ctx.rg
  tags = var.ctx.tags
  ip_configuration {
    name = "internal"
    subnet_id = "${local.first}/subnets/workload"
    private_ip_address_allocation = "Dynamic"
  }
}
resource "azurerm_linux_virtual_machine" "demo" {
  count = length(azurerm_network_interface.vm)
  name = "vm-demo-${var.ctx.name}"
  location = var.ctx.location
  resource_group_name = var.ctx.rg
  size = "Standard_B2s"
  admin_username = "labadmin"
  network_interface_ids = [azurerm_network_interface.vm[0].id]
  tags = var.ctx.tags
  identity { type = "SystemAssigned" }
  admin_ssh_key {
    username = "labadmin"
    public_key = var.options.ssh_public_key
  }
  os_disk {
    caching = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
  }
  source_image_reference {
    publisher = "Canonical"
    offer = "ubuntu-24_04-lts"
    sku = "server"
    version = "latest"
  }
}
