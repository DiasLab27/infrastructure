locals {
  bundle_references = merge(
    { "$storage_account_name" = local.platform.data_lake.storage_account_name },
    module.workspace_config.secret_scope_name == null ? {} : { "$secret_scope" = module.workspace_config.secret_scope_name },
    { for name, id in module.workspace_config.sql_warehouse_ids : "$sql_warehouse:${name}" => id },
    { for name, id in module.workspace_config.cluster_policy_ids : "$cluster_policy:${name}" => id },
  )
}

output "workspace_url" {
  description = "Workspace URL: value of targets.<env>.workspace.host in the bundle."
  value       = local.platform.workspace.url
}

output "bundle_variables" {
  description = "Resolved bundle variables, exported by scripts/export-bundle-vars.sh."
  value       = { for name, value in var.bundle_variables : name => startswith(value, "$") ? local.bundle_references[value] : value }
}

output "catalog_names" {
  description = "Catalogs created."
  value       = module.unity_catalog.catalog_names
}

output "external_location_names" {
  description = "Container => external location name."
  value       = module.unity_catalog.external_location_names
}

output "sql_warehouse_ids" {
  description = "Warehouse name => ID."
  value       = module.workspace_config.sql_warehouse_ids
}

output "cluster_policy_ids" {
  description = "Policy name => ID."
  value       = module.workspace_config.cluster_policy_ids
}

output "serverless_endpoint_names" {
  description = "Private endpoint requests to approve on the storage account."
  value       = try(module.serverless_connectivity[0].endpoint_names, {})
}
