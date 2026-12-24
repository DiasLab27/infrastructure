# Checks the real envs/<env>/*.tfvars. Run by scripts/test.sh, which passes the var files.
mock_provider "azurerm" {
  source = "./tests/mocks"
}

run "environment_is_deployable" {
  assert {
    condition     = !var.is_production || length(azurerm_management_lock.critical) == 3
    error_message = "Production must have its delete locks."
  }
}
