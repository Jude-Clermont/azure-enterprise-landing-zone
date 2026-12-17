variable "ctx" { type = any }
variable "options" { type = any }
data "azurerm_subscription" "current" {}
data "azurerm_resource_group" "platform" { name = var.ctx.rg }
locals {
  rules = {
    uk = { mode="Indexed", test={field="location",notIn=["uksouth","ukwest","global"]} }
    owner = { mode="Indexed", test={field="tags[Owner]",exists="false"} }
    blob = { mode="All", test={allOf=[{field="type",equals="Microsoft.Storage/storageAccounts"},{field="Microsoft.Storage/storageAccounts/allowBlobPublicAccess",equals=true}]} }
    tls = { mode="All", test={allOf=[{field="type",equals="Microsoft.Storage/storageAccounts"},{field="Microsoft.Storage/storageAccounts/minimumTlsVersion",notEquals="TLS1_2"}]} }
  }
}
resource "azurerm_policy_definition" "rule" {
  for_each = local.rules
  name = "lz-${var.ctx.name}-${each.key}"
  display_name = "UK landing zone - ${each.key} - ${var.ctx.name}"
  policy_type = "Custom"
  mode = each.value.mode
  policy_rule = jsonencode({ "if"=each.value.test, then={effect=try(var.options.enforce,false) ? "deny" : "audit"} })
}
resource "azurerm_policy_set_definition" "baseline" {
  name = "baseline-${var.ctx.name}"
  display_name = "Landing zone baseline ${var.ctx.name}"
  policy_type = "Custom"
  dynamic "policy_definition_reference" {
    for_each = azurerm_policy_definition.rule
    content {
      policy_definition_id = policy_definition_reference.value.id
      reference_id = policy_definition_reference.key
    }
  }
}
resource "azurerm_resource_group_policy_assignment" "baseline" {
  name = "baseline-${var.ctx.name}"
  resource_group_id = data.azurerm_resource_group.platform.id
  policy_definition_id = azurerm_policy_set_definition.baseline.id
}
resource "azurerm_management_group" "root" {
  count = try(var.options.hierarchy,false) ? 1 : 0
  name = "lz-${var.ctx.name}"
  parent_management_group_id = try(var.options.parent_id,null)
}
resource "azurerm_management_group" "tier" {
  for_each = toset(try(var.options.hierarchy,false) ? ["platform","landing-zones","sandbox","decommissioned"] : [])
  name = "${var.ctx.name}-${each.key}"
  parent_management_group_id = azurerm_management_group.root[0].id
}
resource "azurerm_management_group" "leaf" {
  for_each = try(var.options.hierarchy,false) ? { identity="platform", connectivity="platform", management="platform", security="platform", corporate="landing-zones", online="landing-zones" } : {}
  name = "${var.ctx.name}-${each.key}"
  parent_management_group_id = azurerm_management_group.tier[each.value].id
}
resource "azurerm_management_group_subscription_association" "existing" {
  for_each = try(var.options.subscriptions,{})
  management_group_id = azurerm_management_group.leaf[each.key].id
  subscription_id = each.value
}
resource "azurerm_role_assignment" "readers" {
  for_each = toset(try(var.options.reader_group_ids,[]))
  scope = data.azurerm_resource_group.platform.id
  role_definition_name = "Reader"
  principal_id = each.key
  principal_type = "Group"
}
