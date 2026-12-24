# The two Databricks subnets are only published once NSG and egress are attached,
# so the workspace can never be created on (or outlive) a half-configured subnet.
output "network" {
  description = "Everything a workspace needs to be injected in this VNet."
  value = {
    vnet_id                    = azurerm_virtual_network.this.id
    host_subnet_name           = azurerm_subnet.databricks["host"].name
    container_subnet_name      = azurerm_subnet.databricks["container"].name
    host_subnet_id             = azurerm_subnet_network_security_group_association.databricks["host"].id
    container_subnet_id        = azurerm_subnet_network_security_group_association.databricks["container"].id
    private_endpoint_subnet_id = azurerm_subnet.private_endpoints.id
  }

  depends_on = [
    azurerm_nat_gateway_public_ip_association.this,
    azurerm_subnet_nat_gateway_association.databricks,
    azurerm_subnet_route_table_association.databricks,
    azurerm_virtual_network_peering.hub,
    azurerm_subnet_network_security_group_association.private_endpoints,
  ]
}

output "egress_public_ip" {
  description = "Stable outbound IP of classic compute (null with a hub firewall). Give it to partners for allow-listing."
  value       = one(azurerm_public_ip.nat[*].ip_address)
}
