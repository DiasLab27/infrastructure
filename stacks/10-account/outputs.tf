output "metastore_id" {
  description = "Set it as metastore_id in envs/*/workspace.tfvars (null when the metastore is not created here)."
  value       = one(databricks_metastore.this[*].id)
}

output "group_names" {
  description = "Groups available for grants."
  value       = keys(databricks_group.entra)
}
