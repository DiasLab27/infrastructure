output "catalog_names" {
  description = "Catalogs created."
  value       = [for c in databricks_catalog.this : c.name]
}

output "schema_names" {
  description = "Schemas created, as catalog.schema."
  value       = [for s in databricks_schema.this : s.id]
}

output "external_location_names" {
  description = "Container name => external location name."
  value       = { for k, l in databricks_external_location.this : k => l.name }
}
