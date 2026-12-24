output "state_backend" {
  description = "Values written to envs/*/backend.hcl by scripts/bootstrap.sh."
  value = {
    subscription_id      = var.subscription_id
    resource_group_name  = azurerm_resource_group.this.name
    storage_account_name = azurerm_storage_account.state.name
  }
}

output "environments" {
  description = "Environment names."
  value       = keys(var.environments)
}

output "identities" {
  description = "Client IDs for the CI service connections (…-infra, …-data) and envs/global/account.tfvars."
  value       = { for k, i in azurerm_user_assigned_identity.deployer : k => i.client_id }
}
