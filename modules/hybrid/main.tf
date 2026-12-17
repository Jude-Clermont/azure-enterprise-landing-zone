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
  vpn = try(var.options.vpn,false)
  er = try(var.options.circuit_id,null)!=null
  resolver = try(var.options.resolver,false)
  gateways = merge(local.vpn ? {vpn="Vpn"} : {},local.er ? {er="ExpressRoute"} : {})
  site = try(var.options.site,null)
}
resource "azurerm_public_ip" "gateway" {
  for_each = merge(local.gateways,try(var.options.bastion,false) ? {bastion="Bastion"} : {})
  name = "pip-${each.key}-${var.ctx.name}"
  resource_group_name = var.ctx.rg
  location = var.ctx.location
  sku = "Standard"
  allocation_method = "Static"
  tags = var.ctx.tags
}
resource "azurerm_bastion_host" "hub" {
  count = try(var.options.bastion,false) ? 1 : 0
  name = "bas-${var.ctx.name}"
  resource_group_name = var.ctx.rg
  location = var.ctx.location
  tags = var.ctx.tags
  sku = "Standard"
  ip_configuration {
    name = "bastion"
    subnet_id = "${local.hub}/subnets/AzureBastionSubnet"
    public_ip_address_id = azurerm_public_ip.gateway["bastion"].id
  }
}
resource "azurerm_virtual_network_gateway" "gw" {
  for_each = local.gateways
  name = "gw-${each.key}-${var.ctx.name}"
  resource_group_name = var.ctx.rg
  location = var.ctx.location
  type = each.value
  sku = each.key=="vpn" ? "VpnGw2AZ" : "ErGw1AZ"
  tags = var.ctx.tags
  ip_configuration {
    name = "primary"
    subnet_id = "${local.hub}/subnets/GatewaySubnet"
    public_ip_address_id = azurerm_public_ip.gateway[each.key].id
  }
  dynamic "vpn_client_configuration" {
    for_each = each.key=="vpn" ? try([var.options.p2s],[]) : []
    content {
      address_space = [vpn_client_configuration.value.pool]
      vpn_client_protocols = ["OpenVPN"]
      vpn_auth_types = ["Certificate"]
      root_certificate {
        name = "client-root"
        public_cert_data = vpn_client_configuration.value.public_ca
      }
    }
  }
}
resource "azurerm_local_network_gateway" "site" {
  count = local.site==null ? 0 : 1
  name = "site-${var.ctx.name}"
  resource_group_name = var.ctx.rg
  location = var.ctx.location
  gateway_address = local.site.ip
  address_space = local.site.cidrs
  tags = var.ctx.tags
}
resource "azurerm_virtual_network_gateway_connection" "site" {
  count = length(azurerm_local_network_gateway.site)
  name = "s2s-${var.ctx.name}"
  resource_group_name = var.ctx.rg
  location = var.ctx.location
  type = "IPsec"
  virtual_network_gateway_id = azurerm_virtual_network_gateway.gw["vpn"].id
  local_network_gateway_id = azurerm_local_network_gateway.site[0].id
  shared_key = sensitive(local.site.psk)
  tags = var.ctx.tags
}
resource "azurerm_virtual_network_gateway_connection" "circuit" {
  count = local.er ? 1 : 0
  name = "er-${var.ctx.name}"
  resource_group_name = var.ctx.rg
  location = var.ctx.location
  type = "ExpressRoute"
  virtual_network_gateway_id = azurerm_virtual_network_gateway.gw["er"].id
  express_route_circuit_id = var.options.circuit_id
  tags = var.ctx.tags
}
resource "azurerm_private_dns_resolver" "hub" {
  count = local.resolver ? 1 : 0
  name = "dns-${var.ctx.name}"
  resource_group_name = var.ctx.rg
  location = var.ctx.location
  virtual_network_id = local.hub
  tags = var.ctx.tags
}
resource "azurerm_private_dns_resolver_inbound_endpoint" "in" {
  count = local.resolver ? 1 : 0
  name = "inbound"
  private_dns_resolver_id = azurerm_private_dns_resolver.hub[0].id
  location = var.ctx.location
  tags = var.ctx.tags
  ip_configurations {
    private_ip_allocation_method = "Dynamic"
    subnet_id = "${local.hub}/subnets/inbound"
  }
}
resource "azurerm_private_dns_resolver_outbound_endpoint" "out" {
  count = local.resolver ? 1 : 0
  name = "outbound"
  private_dns_resolver_id = azurerm_private_dns_resolver.hub[0].id
  location = var.ctx.location
  subnet_id = "${local.hub}/subnets/outbound"
  tags = var.ctx.tags
}
resource "azurerm_private_dns_resolver_dns_forwarding_ruleset" "rules" {
  count = local.resolver ? 1 : 0
  name = "rules-${var.ctx.name}"
  resource_group_name = var.ctx.rg
  location = var.ctx.location
  private_dns_resolver_outbound_endpoint_ids = [azurerm_private_dns_resolver_outbound_endpoint.out[0].id]
  tags = var.ctx.tags
}
resource "azurerm_private_dns_resolver_forwarding_rule" "domain" {
  for_each = try(var.options.forward,{})
  name = "forward-${substr(sha1(each.key),0,8)}"
  dns_forwarding_ruleset_id = azurerm_private_dns_resolver_dns_forwarding_ruleset.rules[0].id
  domain_name = each.key
  target_dns_servers {
    ip_address = each.value
    port = 53
  }
}
resource "azurerm_private_dns_resolver_virtual_network_link" "spoke" {
  for_each = local.resolver ? var.ctx.spokes : {}
  name = each.key
  dns_forwarding_ruleset_id = azurerm_private_dns_resolver_dns_forwarding_ruleset.rules[0].id
  virtual_network_id = replace(local.hub,var.ctx.hub,each.key)
}
