# No Azure access needed: terraform test
mock_provider "azurerm" {
  source = "./tests/mocks"
}

variables {
  project         = "demo"
  environment     = "dev"
  is_production   = false
  location        = "westeurope"
  owner           = "data"
  cost_center     = "cc1"
  subscription_id = "11111111-1111-1111-1111-111111111111"
}

run "secure_defaults" {
  assert {
    condition     = module.data_lake.storage_account_name == "stdemodev${substr(sha1("11111111-1111-1111-1111-111111111111-demo-dev"), 0, 4)}"
    error_message = "Storage account name must be deterministic."
  }
  assert {
    condition     = toset(keys(module.data_lake.container_urls)) == toset(["bronze", "silver", "gold", "unity-catalog"])
    error_message = "The unity-catalog container must always be created."
  }
  assert {
    condition     = output.workspace.url == "https://adb-1234567890123456.7.azuredatabricks.net"
    error_message = "The workspace URL must include the scheme."
  }
  assert {
    condition     = output.key_vault.access_connector_id != null && length(azurerm_databricks_access_connector.key_vault) == 1
    error_message = "unity_catalog mode needs its own access connector."
  }
  assert {
    condition     = length(azurerm_management_lock.critical) == 0
    error_message = "No delete lock expected outside production."
  }
}

run "production_is_locked" {
  variables {
    environment   = "prod"
    is_production = true
    workspace     = { private_link_enabled = true }
    monitoring    = { alert_emails = ["team@example.com"], monthly_budget = 100 }
  }
  assert {
    condition     = length(azurerm_management_lock.critical) == 3
    error_message = "Storage, Key Vault and workspace must be locked in production."
  }
}

run "hub_and_spoke" {
  command = plan
  variables {
    network = {
      egress_mode            = "firewall"
      firewall_private_ip    = "10.0.0.4"
      hub_virtual_network_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/hub/providers/Microsoft.Network/virtualNetworks/hub"
    }
    existing_private_dns_zone_ids = {
      dfs = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/hub/providers/Microsoft.Network/privateDnsZones/privatelink.dfs.core.windows.net"
    }
  }
  assert {
    condition     = output.egress_public_ip == null
    error_message = "No NAT public IP expected behind a firewall."
  }
}

run "existing_network" {
  command = plan
  variables {
    existing_network = {
      vnet_id                    = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/net/providers/Microsoft.Network/virtualNetworks/spoke"
      host_subnet_name           = "host"
      container_subnet_name      = "container"
      host_subnet_id             = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/net/providers/Microsoft.Network/virtualNetworks/spoke/subnets/host"
      container_subnet_id        = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/net/providers/Microsoft.Network/virtualNetworks/spoke/subnets/container"
      private_endpoint_subnet_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/net/providers/Microsoft.Network/virtualNetworks/spoke/subnets/pe"
    }
  }
  assert {
    condition     = length(module.network) == 0
    error_message = "No VNet must be created when one is supplied."
  }
}

run "secret_scope_has_no_uc_connector" {
  command = plan
  variables {
    key_vault = { integration = "secret_scope" }
  }
  assert {
    condition     = length(azurerm_databricks_access_connector.key_vault) == 0
    error_message = "secret_scope mode must not create the Unity Catalog connector."
  }
}

run "rejects_production_without_alerts" {
  command = plan
  variables {
    is_production = true
  }
  expect_failures = [var.monitoring]
}

run "rejects_long_project_name" {
  command = plan
  variables {
    project = "averylongprojectname"
  }
  expect_failures = [var.project]
}
