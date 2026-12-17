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
  origin = try(var.options.origin,null)
  app = try(var.options.gateway_tls,null)
  fd = try(var.options.front_door,false)
  label = "edge-${substr(sha256(local.hub),0,14)}"
}
resource "azurerm_public_ip" "ingress" {
  count = local.app==null ? 0 : 1
  name = "pip-ingress-${var.ctx.name}"
  resource_group_name = var.ctx.rg
  location = var.ctx.location
  allocation_method = "Static"
  sku = "Standard"
  tags = var.ctx.tags
}
resource "azurerm_application_gateway" "waf" {
  count = length(azurerm_public_ip.ingress)
  name = "waf-${var.ctx.name}"
  resource_group_name = var.ctx.rg
  location = var.ctx.location
  tags = var.ctx.tags
  sku {
    name = "WAF_v2"
    tier = "WAF_v2"
    capacity = 2
  }
  identity {
    type = "UserAssigned"
    identity_ids = [local.app.identity_id]
  }
  ssl_certificate {
    name = "listener"
    key_vault_secret_id = local.app.secret_id
  }
  gateway_ip_configuration {
    name = "ingress"
    subnet_id = "${local.hub}/subnets/ingress"
  }
  frontend_port {
    name = "https"
    port = 443
  }
  frontend_ip_configuration {
    name = "public"
    public_ip_address_id = azurerm_public_ip.ingress[0].id
  }
  backend_address_pool {
    name = "app"
    fqdns = [local.origin]
  }
  backend_http_settings {
    name = "secure"
    port = 443
    protocol = "Https"
    cookie_based_affinity = "Disabled"
    pick_host_name_from_backend_address = true
  }
  http_listener {
    name = "public"
    frontend_ip_configuration_name = "public"
    frontend_port_name = "https"
    protocol = "Https"
    ssl_certificate_name = "listener"
  }
  request_routing_rule {
    name = "route"
    priority = 100
    rule_type = "Basic"
    http_listener_name = "public"
    backend_address_pool_name = "app"
    backend_http_settings_name = "secure"
  }
  waf_configuration {
    enabled = true
    firewall_mode = "Prevention"
    rule_set_type = "OWASP"
    rule_set_version = "3.2"
  }
}
resource "azurerm_cdn_frontdoor_profile" "edge" {
  count = local.fd ? 1 : 0
  name = local.label
  resource_group_name = var.ctx.rg
  sku_name = "Standard_AzureFrontDoor"
  tags = var.ctx.tags
}
resource "azurerm_cdn_frontdoor_endpoint" "edge" {
  count = local.fd ? 1 : 0
  name = local.label
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.edge[0].id
  tags = var.ctx.tags
}
resource "azurerm_cdn_frontdoor_origin_group" "edge" {
  count = local.fd ? 1 : 0
  name = "applications"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.edge[0].id
  load_balancing {}
}
resource "azurerm_cdn_frontdoor_origin" "app" {
  count = local.fd ? 1 : 0
  name = "app"
  cdn_frontdoor_origin_group_id = azurerm_cdn_frontdoor_origin_group.edge[0].id
  host_name = local.origin
  origin_host_header = local.origin
  certificate_name_check_enabled = true
}
resource "azurerm_cdn_frontdoor_route" "app" {
  count = local.fd ? 1 : 0
  name = "https"
  cdn_frontdoor_endpoint_id = azurerm_cdn_frontdoor_endpoint.edge[0].id
  cdn_frontdoor_origin_group_id = azurerm_cdn_frontdoor_origin_group.edge[0].id
  cdn_frontdoor_origin_ids = [azurerm_cdn_frontdoor_origin.app[0].id]
  patterns_to_match = ["/*"]
  supported_protocols = ["Http","Https"]
  forwarding_protocol = "HttpsOnly"
  https_redirect_enabled = true
  link_to_default_domain = true
}
