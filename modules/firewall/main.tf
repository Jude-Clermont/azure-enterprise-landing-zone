variable "ctx" { type = any }
variable "options" { type = any }
data "azurerm_virtual_network" "hub" {
  name = var.ctx.hub
  resource_group_name = var.ctx.rg
}
locals {
  hub = data.azurerm_virtual_network.hub.id
}
variable "sku" {
  type = string
  validation {
    condition = contains(["Basic","Standard","Premium"],var.sku)
    error_message = "Choose Basic, Standard or Premium."
  }
}
locals {
  basic = var.sku == "Basic"
  premium = var.sku == "Premium"
  proxy = try(var.options.dns_proxy,!local.basic)
  servers = try(var.options.dns_servers,[])
  tls = try(var.options.tls,null)
  idps = try(var.options.idps,local.premium ? "Alert" : "Off")
  forced = try(var.options.force_tunnel,false)
  manage = local.basic || local.forced
}
resource "azurerm_public_ip" "fw" {
  for_each = toset(local.manage ? ["data","management"] : ["data"])
  name = "pip-fw-${each.key}-${var.ctx.name}"
  location = var.ctx.location
  resource_group_name = var.ctx.rg
  allocation_method = "Static"
  sku = "Standard"
}
resource "azurerm_firewall_policy" "policy" {
  name = "policy-${var.ctx.name}"
  location = var.ctx.location
  resource_group_name = var.ctx.rg
  sku = var.sku
  tags = var.ctx.tags
  # Basic only supports alerting and requires its own management NIC.
  threat_intelligence_mode = local.basic ? "Alert" : "Deny"
  lifecycle {
    precondition {
      condition = !local.basic || (!local.proxy && length(local.servers)==0 && !local.forced)
      error_message = "DNS proxy, custom DNS and this forced tunnel design require Standard or Premium."
    }
    precondition {
      condition = (local.premium || (local.idps=="Off" && local.tls==null)) && contains(["Off","Alert","Deny"],local.idps)
      error_message = "IDPS and TLS inspection require Premium. Use Off, Alert or Deny for IDPS."
    }
  }
  dynamic "dns" {
    for_each = local.basic ? [] : [1]
    content {
      proxy_enabled = local.proxy
      servers = local.servers
    }
  }
  # Premium only. The CA secret stays in Key Vault.
  dynamic "identity" {
    for_each = local.tls == null ? [] : [local.tls]
    content {
      type = "UserAssigned"
      identity_ids = [identity.value.identity_id]
    }
  }
  dynamic "tls_certificate" {
    for_each = local.tls == null ? [] : [local.tls]
    content {
      name = "inspection-ca"
      key_vault_secret_id = tls_certificate.value.secret_id
    }
  }
  dynamic "intrusion_detection" {
    for_each = local.premium ? [1] : []
    content { mode = local.idps }
  }
}
resource "azurerm_firewall" "hub" {
  name = "fw-${var.ctx.name}"
  location = var.ctx.location
  resource_group_name = var.ctx.rg
  sku_name = "AZFW_VNet"
  sku_tier = var.sku
  firewall_policy_id = azurerm_firewall_policy.policy.id
  tags = var.ctx.tags
  ip_configuration {
    name = "data"
    subnet_id = "${local.hub}/subnets/AzureFirewallSubnet"
    public_ip_address_id = azurerm_public_ip.fw["data"].id
  }
  dynamic "management_ip_configuration" {
    for_each = local.manage ? [1] : []
    content {
      name = "management"
      subnet_id = "${local.hub}/subnets/AzureFirewallManagementSubnet"
      public_ip_address_id = azurerm_public_ip.fw["management"].id
    }
  }
}
resource "azurerm_firewall_policy_rule_collection_group" "rules" {
  name = "approved-egress"
  firewall_policy_id = azurerm_firewall_policy.policy.id
  priority = 200
  application_rule_collection {
    name = "web"
    priority = 300
    action = "Allow"
    rule {
      name = "approved-https"
      source_addresses = values(var.ctx.spokes)
      destination_fqdns = try(var.options.web_allow,["learn.microsoft.com"])
      terminate_tls = local.tls != null
      protocols {
        type = "Https"
        port = 443
      }
    }
  }
  dynamic "network_rule_collection" {
    for_each = try(var.options.private_https,null) == null ? [] : [var.options.private_https]
    content {
      name = "private-https"
      priority = 200
      action = "Allow"
      rule {
        name = "approved-flow"
        protocols = ["TCP"]
        source_addresses = [network_rule_collection.value.source]
        destination_addresses = [network_rule_collection.value.destination]
        destination_ports = ["443"]
      }
    }
  }
}
resource "azurerm_route_table" "spoke" {
  for_each = var.ctx.spokes
  name = "rt-${each.key}"
  location = var.ctx.location
  resource_group_name = var.ctx.rg
  bgp_route_propagation_enabled = false
  dynamic "route" {
    for_each = merge({ internet = "0.0.0.0/0" },{for k,v in var.ctx.spokes : k=>v if k!=each.key})
    content {
      name = route.key
      address_prefix = route.value
      next_hop_type = "VirtualAppliance"
      next_hop_in_ip_address = azurerm_firewall.hub.ip_configuration[0].private_ip_address
    }
  }
}
resource "azurerm_subnet_route_table_association" "spoke" {
  for_each = var.ctx.spokes
  subnet_id = "${replace(local.hub,var.ctx.hub,each.key)}/subnets/workload"
  route_table_id = azurerm_route_table.spoke[each.key].id
}
resource "azurerm_route_table" "forced" {
  count = local.forced ? 1 : 0
  name = "rt-forced-${var.ctx.name}"
  location = var.ctx.location
  resource_group_name = var.ctx.rg
  route {
    name = "upstream"
    address_prefix = "0.0.0.0/0"
    next_hop_type = "VirtualAppliance"
    next_hop_in_ip_address = var.options.upstream_ip
  }
}
resource "azurerm_subnet_route_table_association" "forced" {
  count = local.forced ? 1 : 0
  subnet_id = "${local.hub}/subnets/AzureFirewallSubnet"
  route_table_id = azurerm_route_table.forced[0].id
}
data "azurerm_log_analytics_workspace" "logs" {
  name = "logs-${var.ctx.name}"
  resource_group_name = var.ctx.rg
}
resource "azurerm_monitor_diagnostic_setting" "fw" {
  name = "firewall-audit"
  target_resource_id = azurerm_firewall.hub.id
  log_analytics_workspace_id = data.azurerm_log_analytics_workspace.logs.id
  log_analytics_destination_type = "Dedicated"
  enabled_log { category_group = "allLogs" }
}
output "private_ip" { value = azurerm_firewall.hub.ip_configuration[0].private_ip_address }
