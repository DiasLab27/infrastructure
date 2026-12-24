mock_provider "azurerm" {
  mock_resource "azurerm_databricks_workspace" {
    defaults = { id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Databricks/workspaces/dbw" }
  }
}

variables {
  name                        = "dbw-demo"
  resource_group_name         = "rg"
  managed_resource_group_name = "rg-managed"
  location                    = "westeurope"
  network = {
    vnet_id                    = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/v"
    host_subnet_name           = "host"
    container_subnet_name      = "container"
    host_subnet_id             = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/v/subnets/host"
    container_subnet_id        = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/v/subnets/container"
    private_endpoint_subnet_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/v/subnets/pe"
  }
}

run "no_public_ip" {
  command = plan
  assert {
    condition     = azurerm_databricks_workspace.this.custom_parameters[0].no_public_ip && azurerm_databricks_workspace.this.sku == "premium"
    error_message = "Clusters must have no public IP, on a premium workspace."
  }
  assert {
    condition     = azurerm_databricks_workspace.this.network_security_group_rules_required == "AllRules" && length(azurerm_private_endpoint.this) == 0
    error_message = "Without Private Link, the standard NSG rules are required."
  }
}

run "private_link" {
  command = apply
  variables {
    private_link_enabled          = true
    public_network_access_enabled = false
    private_dns_zone_id           = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Network/privateDnsZones/dbx"
  }
  assert {
    condition     = azurerm_databricks_workspace.this.network_security_group_rules_required == "NoAzureDatabricksRules" && keys(azurerm_private_endpoint.this) == ["databricks_ui_api"]
    error_message = "Private Link needs its endpoint and NoAzureDatabricksRules."
  }
}

run "rejects_unreachable_workspace" {
  command = plan
  variables {
    public_network_access_enabled = false
  }
  expect_failures = [var.public_network_access_enabled]
}
