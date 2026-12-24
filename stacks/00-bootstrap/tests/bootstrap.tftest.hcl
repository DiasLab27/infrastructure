mock_provider "azurerm" {
  mock_data "azurerm_client_config" {
    defaults = { object_id = "33333333-3333-3333-3333-333333333333" }
  }
  mock_data "azurerm_role_definition" {
    defaults = { role_definition_id = "ba92f5b4-2d11-453d-a403-e96b0029c9fe" }
  }
  mock_resource "azurerm_user_assigned_identity" {
    defaults = {
      id           = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id"
      principal_id = "55555555-5555-5555-5555-555555555555"
    }
  }
}

variables {
  project                    = "demo"
  location                   = "westeurope"
  subscription_id            = "11111111-1111-1111-1111-111111111111"
  state_storage_account_name = "stdemotfstate"
  environments = {
    dev  = { subscription_id = "11111111-1111-1111-1111-111111111111" }
    prod = { subscription_id = "66666666-6666-6666-6666-666666666666", infra_credentials = { ado = { issuer = "https://login.microsoftonline.com/t/v2.0", subject = "s" } } }
  }
}

run "isolated_state_and_identities" {
  command = plan
  assert {
    condition     = toset(keys(azurerm_storage_container.state)) == toset(["dev", "global", "prod"]) && length(azurerm_user_assigned_identity.deployer) == 4
    error_message = "One state container per environment, two identities each."
  }
  assert {
    condition     = keys(azurerm_federated_identity_credential.ci) == ["prod-infra-ado"]
    error_message = "Unexpected CI trust."
  }
  assert {
    condition     = !azurerm_storage_account.state.shared_access_key_enabled && azurerm_storage_account.state.blob_properties[0].versioning_enabled
    error_message = "State must be versioned and key-less."
  }
  assert {
    condition     = alltrue([for r in azurerm_role_assignment.role_administrator : strcontains(r.condition, "GuidEquals {ba92f5b4")])
    error_message = "Role delegation must be restricted."
  }
}

run "rejects_reserved_name" {
  command = plan
  variables {
    environments = { global = { subscription_id = "11111111-1111-1111-1111-111111111111" } }
  }
  expect_failures = [var.environments]
}
