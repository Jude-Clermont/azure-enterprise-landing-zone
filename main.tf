terraform {
  required_version = ">= 1.9, < 2.0"
  backend "azurerm" {}
  required_providers {
    azurerm = {
      source = "hashicorp/azurerm"
      version = "~> 4.50"
    }
  }
}

provider "azurerm" {
  features {}
  storage_use_azuread = true
}

variable "environment" {
  type = string
  validation {
    condition = can(regex("^[a-z][a-z0-9]{1,7}$", var.environment))
    error_message = "Use two to eight lowercase letters or digits, beginning with a letter."
  }
}
variable "region" {
  default = "uksouth"
  validation {
    condition = contains(["uksouth","ukwest"], var.region)
    error_message = "Select uksouth or ukwest."
  }
}
variable "profile" {
  default = "lab"
  validation {
    condition = contains(["lab","standard","enterprise"],var.profile)
    error_message = "Choose lab, standard or enterprise."
  }
}
variable "deployment" {
  type = string
  validation {
    condition = contains(["network","firewall","governance","hybrid","edge","workloads"],var.deployment)
    error_message = "Unknown deployment."
  }
}
variable "options" {
  type = any
  default = {}
  sensitive = false
}
locals {
  suffix = "${var.environment}-${var.region}"
  group = "rg-lz-${local.suffix}"
  settings = {
    lab = { sku = "Basic", spokes = 2, retention = 30 }
    standard = { sku = "Standard", spokes = 3, retention = 60 }
    enterprise = { sku = "Premium", spokes = 4, retention = 90 }
  }[var.profile]
  block = try(var.options.address_space, var.region == "uksouth" ? "10.64.0.0/16" : "10.65.0.0/16")
  ctx = {
    name = local.suffix
    rg = local.group
    location = var.region
    hub = "hub-${local.suffix}"
    prefix = local.block
    spokes = { for i in range(local.settings.spokes) : "spoke-${i+1}-${local.suffix}" => cidrsubnet(local.block,4,i+1) }
    tags = { Environment = var.environment, ManagedBy = "Terraform", Profile = var.profile, Owner = "platform" }
    retention = local.settings.retention
  }
}

module "network" {
  source = "./modules/network"
  count = var.deployment == "network" ? 1 : 0
  ctx = local.ctx
  options = var.options
}

module "firewall" {
  source = "./modules/firewall"
  count = var.deployment == "firewall" ? 1 : 0
  ctx = local.ctx
  options = var.options
  sku = try(var.options.firewall_sku, local.settings.sku)
}

module "governance" {
  source = "./modules/governance"
  count = var.deployment == "governance" ? 1 : 0
  ctx = local.ctx
  options = var.options
}

module "hybrid" {
  source = "./modules/hybrid"
  count = var.deployment == "hybrid" ? 1 : 0
  ctx = local.ctx
  options = var.options
}

module "edge" {
  source = "./modules/edge"
  count = var.deployment == "edge" ? 1 : 0
  ctx = local.ctx
  options = var.options
}

module "workloads" {
  source = "./modules/workloads"
  count = var.deployment == "workloads" ? 1 : 0
  ctx = local.ctx
  options = var.options
}
output "firewall_ip" { value = try(module.firewall[0].private_ip,null) }
