locals {
  host_cidr      = coalesce(var.subnet_cidrs.host, cidrsubnet(var.address_space, 2, 0))
  container_cidr = coalesce(var.subnet_cidrs.container, cidrsubnet(var.address_space, 2, 1))
  pe_cidr        = coalesce(var.subnet_cidrs.private_endpoints, cidrsubnet(var.address_space, 4, 8))

  databricks_subnets = {
    host      = local.host_cidr
    container = local.container_cidr
  }
}

resource "azurerm_virtual_network" "this" {
  name                = "vnet-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  address_space       = [var.address_space]
  dns_servers         = var.dns_servers
  tags                = var.tags
}

# ---------------------------------------------------------------------------
# Databricks subnets (VNet injection)
# ---------------------------------------------------------------------------
# No security_rule is declared on purpose: Databricks injects the rules it needs
# through the subnet delegation, and declaring them here would cause a permanent diff.
resource "azurerm_network_security_group" "databricks" {
  name                = "nsg-${var.name_prefix}-dbx"
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags
}

resource "azurerm_subnet" "databricks" {
  for_each = local.databricks_subnets

  name                            = "snet-dbx-${each.key}"
  resource_group_name             = var.resource_group_name
  virtual_network_name            = azurerm_virtual_network.this.name
  address_prefixes                = [each.value]
  default_outbound_access_enabled = false

  delegation {
    name = "databricks"
    service_delegation {
      name = "Microsoft.Databricks/workspaces"
      actions = [
        "Microsoft.Network/virtualNetworks/subnets/join/action",
        "Microsoft.Network/virtualNetworks/subnets/prepareNetworkPolicies/action",
        "Microsoft.Network/virtualNetworks/subnets/unprepareNetworkPolicies/action",
      ]
    }
  }
}

resource "azurerm_subnet_network_security_group_association" "databricks" {
  for_each = azurerm_subnet.databricks

  subnet_id                 = each.value.id
  network_security_group_id = azurerm_network_security_group.databricks.id
}

# ---------------------------------------------------------------------------
# Private endpoint subnet
# ---------------------------------------------------------------------------
resource "azurerm_network_security_group" "private_endpoints" {
  name                = "nsg-${var.name_prefix}-pe"
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags

  # 443: storage, Key Vault, Databricks UI/API.
  # 3306, 6666, 8443-8451: classic compute to the Databricks control plane over Private Link.
  security_rule {
    name                       = "allow-vnet-inbound"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    source_address_prefix      = "VirtualNetwork"
    destination_address_prefix = "VirtualNetwork"
    destination_port_ranges    = ["443", "3306", "6666", "8443-8451"]
  }

  security_rule {
    name                       = "deny-all-inbound"
    priority                   = 4096
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
    destination_port_range     = "*"
  }
}

resource "azurerm_subnet" "private_endpoints" {
  name                              = "snet-private-endpoints"
  resource_group_name               = var.resource_group_name
  virtual_network_name              = azurerm_virtual_network.this.name
  address_prefixes                  = [local.pe_cidr]
  default_outbound_access_enabled   = false
  private_endpoint_network_policies = "NetworkSecurityGroupEnabled"
}

resource "azurerm_subnet_network_security_group_association" "private_endpoints" {
  subnet_id                 = azurerm_subnet.private_endpoints.id
  network_security_group_id = azurerm_network_security_group.private_endpoints.id
}

# ---------------------------------------------------------------------------
# Egress: NAT gateway ...
# ---------------------------------------------------------------------------
resource "azurerm_public_ip" "nat" {
  count = var.egress_mode == "nat_gateway" ? 1 : 0

  name                = "pip-${var.name_prefix}-nat"
  resource_group_name = var.resource_group_name
  location            = var.location
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_nat_gateway" "this" {
  count = var.egress_mode == "nat_gateway" ? 1 : 0

  name                = "ng-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  sku_name            = "Standard"
  tags                = var.tags
}

resource "azurerm_nat_gateway_public_ip_association" "this" {
  count = var.egress_mode == "nat_gateway" ? 1 : 0

  nat_gateway_id       = azurerm_nat_gateway.this[0].id
  public_ip_address_id = azurerm_public_ip.nat[0].id
}

resource "azurerm_subnet_nat_gateway_association" "databricks" {
  for_each = var.egress_mode == "nat_gateway" ? azurerm_subnet.databricks : {}

  subnet_id      = each.value.id
  nat_gateway_id = azurerm_nat_gateway.this[0].id
}

# ... or hub firewall
resource "azurerm_route_table" "databricks" {
  count = var.egress_mode == "firewall" ? 1 : 0

  name                          = "rt-${var.name_prefix}-dbx"
  resource_group_name           = var.resource_group_name
  location                      = var.location
  bgp_route_propagation_enabled = false
  tags                          = var.tags

  route {
    name                   = "default-to-firewall"
    address_prefix         = "0.0.0.0/0"
    next_hop_type          = "VirtualAppliance"
    next_hop_in_ip_address = var.firewall_private_ip
  }
}

resource "azurerm_subnet_route_table_association" "databricks" {
  for_each = var.egress_mode == "firewall" ? azurerm_subnet.databricks : {}

  subnet_id      = each.value.id
  route_table_id = azurerm_route_table.databricks[0].id
}

resource "azurerm_virtual_network_peering" "hub" {
  count = var.hub_virtual_network_id == null ? 0 : 1

  name                      = "peer-to-hub"
  resource_group_name       = var.resource_group_name
  virtual_network_name      = azurerm_virtual_network.this.name
  remote_virtual_network_id = var.hub_virtual_network_id
  allow_forwarded_traffic   = true
}
