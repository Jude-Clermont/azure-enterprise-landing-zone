variable "ctx" { type = any }
variable "options" { type = any }
resource "azurerm_resource_group" "platform" {
  name = var.ctx.rg
  location = var.ctx.location
  tags = var.ctx.tags
}
resource "azurerm_network_ddos_protection_plan" "hub" {
  count = try(var.options.ddos,false) ? 1 : 0
  name = "ddos-${var.ctx.name}"
  resource_group_name = azurerm_resource_group.platform.name
  location = var.ctx.location
}
resource "azurerm_virtual_network" "net" {
  for_each = merge(var.ctx.spokes,{(var.ctx.hub) = cidrsubnet(var.ctx.prefix,4,0)})
  name = each.key
  resource_group_name = azurerm_resource_group.platform.name
  location = var.ctx.location
  address_space = [each.value]
  tags = var.ctx.tags
  dynamic "ddos_protection_plan" {
    for_each = azurerm_network_ddos_protection_plan.hub
    content {
      id = ddos_protection_plan.value.id
      enable = true
    }
  }
}
locals {
  hub_subnets = { AzureFirewallSubnet = 0, AzureFirewallManagementSubnet = 1, GatewaySubnet = 2, AzureBastionSubnet = 3, inbound = 4, outbound = 5, ingress = 6 }
}
resource "azurerm_subnet" "hub" {
  for_each = local.hub_subnets
  name = each.key
  resource_group_name = var.ctx.rg
  virtual_network_name = azurerm_virtual_network.net[var.ctx.hub].name
  address_prefixes = [cidrsubnet(var.ctx.prefix,8,each.value)]
  dynamic "delegation" {
    for_each = contains(["inbound","outbound"],each.key) ? [1] : []
    content {
      name = "resolver"
      service_delegation {
        name = "Microsoft.Network/dnsResolvers"
        actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
      }
    }
  }
}
resource "azurerm_subnet" "app" {
  for_each = var.ctx.spokes
  name = "workload"
  resource_group_name = var.ctx.rg
  virtual_network_name = azurerm_virtual_network.net[each.key].name
  address_prefixes = [cidrsubnet(each.value,4,0)]
  default_outbound_access_enabled = false
}
resource "azurerm_network_security_group" "app" {
  for_each = var.ctx.spokes
  name = "nsg-${each.key}"
  location = var.ctx.location
  resource_group_name = azurerm_resource_group.platform.name
  security_rule {
    name = "deny-other-spokes"
    priority = 4000
    direction = "Inbound"
    access = "Deny"
    protocol = "*"
    source_port_range = "*"
    destination_port_range = "*"
    source_address_prefixes = [for k,v in var.ctx.spokes : v if k != each.key]
    destination_address_prefix = "*"
  }
}
resource "azurerm_subnet_network_security_group_association" "app" {
  for_each = azurerm_subnet.app
  subnet_id = each.value.id
  network_security_group_id = azurerm_network_security_group.app[each.key].id
}
resource "azurerm_virtual_network_peering" "out" {
  for_each = var.ctx.spokes
  name = "to-${each.key}"
  resource_group_name = var.ctx.rg
  virtual_network_name = azurerm_virtual_network.net[var.ctx.hub].name
  remote_virtual_network_id = azurerm_virtual_network.net[each.key].id
  allow_forwarded_traffic = true
  allow_gateway_transit = true
}
resource "azurerm_virtual_network_peering" "back" {
  for_each = var.ctx.spokes
  name = "to-hub"
  resource_group_name = var.ctx.rg
  virtual_network_name = azurerm_virtual_network.net[each.key].name
  remote_virtual_network_id = azurerm_virtual_network.net[var.ctx.hub].id
  allow_forwarded_traffic = true
  use_remote_gateways = try(var.options.gateway_transit,false)
  depends_on = [azurerm_virtual_network_peering.out]
}
resource "azurerm_private_dns_zone" "blob" {
  name = "privatelink.blob.core.windows.net"
  resource_group_name = azurerm_resource_group.platform.name
}
resource "azurerm_private_dns_zone_virtual_network_link" "blob" {
  for_each = azurerm_virtual_network.net
  name = each.key
  resource_group_name = var.ctx.rg
  private_dns_zone_name = azurerm_private_dns_zone.blob.name
  virtual_network_id = each.value.id
}
resource "azurerm_log_analytics_workspace" "logs" {
  name = "logs-${var.ctx.name}"
  location = var.ctx.location
  resource_group_name = azurerm_resource_group.platform.name
  retention_in_days = var.ctx.retention
  sku = "PerGB2018"
}
