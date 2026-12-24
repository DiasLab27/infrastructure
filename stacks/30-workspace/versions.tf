terraform {
  required_version = ">= 1.9.0"

  required_providers {
    databricks = {
      source  = "databricks/databricks"
      version = "~> 1.149"
    }
  }

  backend "azurerm" {}
}

data "terraform_remote_state" "platform" {
  backend = "azurerm"
  config  = merge(var.state_backend, { key = "20-platform.tfstate", use_azuread_auth = true })
}

locals {
  platform = data.terraform_remote_state.platform.outputs
}

provider "databricks" {
  host                        = local.platform.workspace.url
  azure_workspace_resource_id = local.platform.workspace.resource_id
  auth_type                   = var.databricks_auth_type
  azure_tenant_id             = var.azure_tenant_id
}

# Only used when metastore_id is set or serverless_private_connectivity is enabled.
# The caller must then be a Databricks account admin.
provider "databricks" {
  alias           = "account"
  host            = "https://accounts.azuredatabricks.net"
  account_id      = var.databricks_account_id
  auth_type       = var.databricks_auth_type
  azure_tenant_id = var.azure_tenant_id
}
