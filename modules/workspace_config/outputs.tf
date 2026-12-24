output "sql_warehouse_ids" {
  description = "Warehouse name => ID."
  value       = { for name, w in databricks_sql_endpoint.this : name => w.id }
}

output "cluster_policy_ids" {
  description = "Policy name => ID."
  value       = { for name, p in databricks_cluster_policy.this : name => p.id }
}

output "secret_scope_name" {
  description = "Name of the Key Vault-backed secret scope (null when disabled)."
  value       = one(databricks_secret_scope.key_vault[*].name)
}
