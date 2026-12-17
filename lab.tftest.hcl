mock_provider "azurerm" {}
run "lab" {
  command = plan
  variables {
    deployment = "network"
    environment = "dev"
  }
  assert {
    condition = length(local.ctx.spokes)==2 && local.ctx.location=="uksouth"
    error_message = "Unexpected lab defaults."
  }
}
run "secondary" {
  command = plan
  variables {
    environment = "prod"
    deployment = "network"
    region = "ukwest"
    profile = "enterprise"
  }
  assert {
    condition = length(local.ctx.spokes)==4 && local.ctx.prefix=="10.65.0.0/16"
    error_message = "Secondary range or spoke count changed."
  }
}
