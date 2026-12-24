output "ncc_id" {
  description = "Network connectivity configuration attached to the workspace."
  value       = local.ncc_id
}

output "endpoint_names" {
  description = "Private endpoint connection names to approve on the Azure side."
  value       = { for k, r in databricks_mws_ncc_private_endpoint_rule.this : k => r.endpoint_name }
}
