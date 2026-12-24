# Checks the real envs/<env>/*.tfvars. Run by scripts/test.sh, which passes the var files.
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
  state_backend = {
    subscription_id      = "11111111-1111-1111-1111-111111111111"
    resource_group_name  = "rg"
    storage_account_name = "st"
    container_name       = "env"
  }
}

run "environment_is_deployable" {
  assert {
    condition     = length(output.catalog_names) > 0 && alltrue([for v in output.bundle_variables : length(v) > 0])
    error_message = "The environment must create a catalog and resolve every bundle variable."
  }
}

# The other Key Vault mode must work with the same files
run "with_secret_scope" {
  command = plan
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
          integration         = "secret_scope"
          access_connector_id = null
        }
      }
    }
  }
}
