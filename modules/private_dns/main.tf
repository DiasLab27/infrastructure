locals {
  zones_to_create = { for key, name in var.zones : key => name if !contains(keys(var.existing_zone_ids), key) }
}

resource "azurerm_private_dns_zone" "this" {
  for_each = local.zones_to_create

  name                = each.value
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "this" {
  for_each = local.zones_to_create

  name                = "link-${each.key}"
  private_dns_zone_id = azurerm_private_dns_zone.this[each.key].id
  virtual_network_id  = var.virtual_network_id
  tags                = var.tags
}
