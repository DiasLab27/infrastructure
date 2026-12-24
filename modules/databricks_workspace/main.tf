resource "azurerm_databricks_workspace" "this" {
  name                        = var.name
  resource_group_name         = var.resource_group_name
  location                    = var.location
  managed_resource_group_name = var.managed_resource_group_name
  sku                         = "premium" # required by Unity Catalog, Private Link and access control
  tags                        = var.tags

  infrastructure_encryption_enabled     = true
  public_network_access_enabled         = var.public_network_access_enabled
  network_security_group_rules_required = var.private_link_enabled ? "NoAzureDatabricksRules" : "AllRules"

  custom_parameters {
    no_public_ip                                         = true # secure cluster connectivity
    virtual_network_id                                   = var.network.vnet_id
    public_subnet_name                                   = var.network.host_subnet_name
    private_subnet_name                                  = var.network.container_subnet_name
    public_subnet_network_security_group_association_id  = var.network.host_subnet_id
    private_subnet_network_security_group_association_id = var.network.container_subnet_id
  }

  dynamic "enhanced_security_compliance" {
    for_each = length(var.compliance_security_profile_standards) > 0 ? [1] : []
    content {
      # The compliance profile requires the two other options.
      automatic_cluster_update_enabled      = true
      enhanced_security_monitoring_enabled  = true
      compliance_security_profile_enabled   = true
      compliance_security_profile_standards = var.compliance_security_profile_standards
    }
  }
}

locals {
  private_endpoints = concat(
    var.private_link_enabled ? ["databricks_ui_api"] : [],
    var.browser_authentication_endpoint_enabled ? ["browser_authentication"] : [],
  )
}

resource "azurerm_private_endpoint" "this" {
  for_each = toset(local.private_endpoints)

  name                = "pe-${var.name}-${replace(each.value, "_", "-")}"
  resource_group_name = var.resource_group_name
  location            = var.location
  subnet_id           = var.network.private_endpoint_subnet_id
  tags                = var.tags

  private_service_connection {
    name                           = "psc-${var.name}-${replace(each.value, "_", "-")}"
    private_connection_resource_id = azurerm_databricks_workspace.this.id
    subresource_names              = [each.value]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [var.private_dns_zone_id]
  }
}
