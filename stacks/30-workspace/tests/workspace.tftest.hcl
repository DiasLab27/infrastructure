# No Azure or Databricks access needed: terraform test
mock_provider "databricks" {}
mock_provider "databricks" {
  alias = "account"
}

override_data {
  target = data.terraform_remote_state.platform
  values = {
    outputs = {
      workspace = {
        url          = "https://adb-1234567890123456.7.azuredatabricks.net"
        workspace_id = "1234567890123456"
        resource_id  = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Databricks/workspaces/dbw"
      }
      data_lake = {
        storage_account_id   = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Storage/storageAccounts/stdemo"
        storage_account_name = "stdemo"
        access_connector_id  = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Databricks/accessConnectors/ac"
        file_events_enabled  = true
        container_urls = {
          bronze          = "abfss://bronze@stdemo.dfs.core.windows.net/"
          silver          = "abfss://silver@stdemo.dfs.core.windows.net/"
          gold            = "abfss://gold@stdemo.dfs.core.windows.net/"
          "unity-catalog" = "abfss://unity-catalog@stdemo.dfs.core.windows.net/"
        }
      }
      key_vault = {
        id                  = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv"
        name                = "kvdemo"
        uri                 = "https://kvdemo.vault.azure.net/"
        integration         = "unity_catalog"
        access_connector_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.Databricks/accessConnectors/kv"
      }
    }
  }
}

variables {
  project               = "demo"
  environment           = "dev"
  is_production         = false
  location              = "westeurope"
  owner                 = "data"
  cost_center           = "cc1"
  databricks_account_id = "44444444-4444-4444-4444-444444444444"
  state_backend = {
    subscription_id      = "11111111-1111-1111-1111-111111111111"
    resource_group_name  = "rg"
    storage_account_name = "st"
    container_name       = "dev"
  }
}

run "full_configuration" {
  variables {
    admin_groups                 = ["admins"]
    user_groups                  = ["engineers"]
    data_deployer_application_id = "55555555-5555-5555-5555-555555555555"
    secret_reader_groups         = ["engineers"]
    secrets_schema               = { catalog = "demo_dev", name = "secrets" }
    catalogs = {
      demo_dev = {
        grants = { engineers = ["USE_CATALOG"] }
        schemas = {
          bronze = {
            managed_container = "bronze"
            grants            = { engineers = ["USE_SCHEMA"] }
            volumes           = { landing = { container = "bronze", path = "raw" } }
          }
          gold = {}
        }
      }
    }
    sql_warehouses   = { analytics = { use_groups = ["engineers"] } }
    bundle_variables = { catalog = "demo_dev", account = "$storage_account_name", warehouse = "$sql_warehouse:analytics" }
  }
  assert {
    condition     = output.bundle_variables.account == "stdemo" && output.bundle_variables.catalog == "demo_dev" && length(output.bundle_variables.warehouse) > 0
    error_message = "Bundle references must be resolved."
  }
  assert {
    condition     = toset(keys(output.cluster_policy_ids)) == toset(["personal", "shared", "jobs"])
    error_message = "The three built-in policies are expected."
  }
  assert {
    condition     = toset(keys(output.serverless_endpoint_names)) == toset(["dfs", "blob"])
    error_message = "Serverless compute needs dfs and blob endpoints."
  }
}

run "warns_when_serverless_is_cut_off" {
  command = plan
  variables {
    serverless_private_connectivity = { enabled = false }
    sql_warehouses                  = { analytics = {} }
  }
  expect_failures = [check.serverless_can_reach_the_lake]
}

run "rejects_connectivity_without_account" {
  command = plan
  variables {
    databricks_account_id = null
  }
  expect_failures = [var.serverless_private_connectivity]
}
