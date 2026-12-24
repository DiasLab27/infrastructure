output "zone_ids" {
  description = "Logical key => private DNS zone ID, whether created here or supplied."
  value = merge(
    { for key, zone in azurerm_private_dns_zone.this : key => zone.id },
    { for key, id in var.existing_zone_ids : key => id if contains(keys(var.zones), key) },
  )
}
