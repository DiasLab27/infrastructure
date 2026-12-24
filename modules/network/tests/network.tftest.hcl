mock_provider "azurerm" {}

variables {
  name_prefix         = "demo-dev"
  resource_group_name = "rg"
  location            = "westeurope"
  address_space       = "10.10.0.0/20"
}

run "derived_subnets" {
  command = plan
  assert {
    condition     = azurerm_subnet.databricks["host"].address_prefixes == tolist(["10.10.0.0/22"]) && azurerm_subnet.databricks["container"].address_prefixes == tolist(["10.10.4.0/22"]) && azurerm_subnet.private_endpoints.address_prefixes == tolist(["10.10.8.0/24"])
    error_message = "Unexpected subnet layout."
  }
  assert {
    condition     = alltrue([for s in azurerm_subnet.databricks : !s.default_outbound_access_enabled]) && length(azurerm_nat_gateway.this) == 1
    error_message = "Egress must go through the NAT gateway only."
  }
}

run "firewall_egress" {
  command = plan
  variables {
    egress_mode         = "firewall"
    firewall_private_ip = "10.0.0.4"
  }
  assert {
    condition     = length(azurerm_nat_gateway.this) == 0 && length(azurerm_subnet_route_table_association.databricks) == 2
    error_message = "Both subnets must route to the firewall."
  }
}

run "rejects_firewall_without_ip" {
  command = plan
  variables {
    egress_mode = "firewall"
  }
  expect_failures = [var.firewall_private_ip]
}

run "rejects_small_vnet" {
  command = plan
  variables {
    address_space = "10.10.0.0/26"
  }
  expect_failures = [var.address_space]
}
