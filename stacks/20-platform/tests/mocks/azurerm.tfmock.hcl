# Realistic IDs: the provider validates their format even in tests
mock_data "azurerm_client_config" {
  defaults = { tenant_id = "22222222-2222-2222-2222-222222222222" }
}
mock_resource "azurerm_resource_group" {
  defaults = { id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg" }
}
mock_resource "azurerm_virtual_network" {
  defaults = { id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet" }
}
mock_resource "azurerm_subnet" {
  defaults = { id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet" }
}
mock_resource "azurerm_subnet_network_security_group_association" {
  defaults = { id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet" }
}
mock_resource "azurerm_network_security_group" {
  defaults = { id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Network/networkSecurityGroups/nsg" }
}
mock_resource "azurerm_nat_gateway" {
  defaults = { id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Network/natGateways/ng" }
}
mock_resource "azurerm_public_ip" {
  defaults = { id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Network/publicIPAddresses/pip" }
}
mock_resource "azurerm_route_table" {
  defaults = { id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Network/routeTables/rt" }
}
mock_resource "azurerm_private_dns_zone" {
  defaults = { id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Network/privateDnsZones/zone" }
}
mock_resource "azurerm_storage_account" {
  defaults = { id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Storage/storageAccounts/stlake" }
}
mock_resource "azurerm_key_vault" {
  defaults = {
    id        = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv"
    vault_uri = "https://kv.vault.azure.net/"
  }
}
mock_resource "azurerm_databricks_access_connector" {
  defaults = {
    id       = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Databricks/accessConnectors/ac"
    identity = { principal_id = "33333333-3333-3333-3333-333333333333", tenant_id = "22222222-2222-2222-2222-222222222222" }
  }
}
mock_resource "azurerm_databricks_workspace" {
  defaults = {
    id            = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Databricks/workspaces/dbw"
    workspace_id  = "1234567890123456"
    workspace_url = "adb-1234567890123456.7.azuredatabricks.net"
  }
}
mock_resource "azurerm_log_analytics_workspace" {
  defaults = { id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.OperationalInsights/workspaces/log" }
}
mock_resource "azurerm_monitor_action_group" {
  defaults = { id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Insights/actionGroups/ag" }
}
