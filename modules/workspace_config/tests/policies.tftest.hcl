mock_provider "databricks" {}

variables {
  tags             = { CostCenter = "cc1" }
  admin_groups     = ["admins"]
  user_groups      = ["admins", "engineers"]
  cluster_policies = { shared_groups = ["engineers"] }
}

run "policies_limit_cost" {
  command = plan
  assert {
    condition     = jsondecode(databricks_cluster_policy.this["shared"].definition)["autotermination_minutes"].maxValue == 60 && jsondecode(databricks_cluster_policy.this["shared"].definition)["custom_tags.CostCenter"].value == "cc1"
    error_message = "Auto-termination and cost tags must be enforced."
  }
  assert {
    condition     = keys(databricks_permission_assignment.users) == ["engineers"]
    error_message = "An admin group must not be assigned twice."
  }
  assert {
    condition     = databricks_workspace_conf.this.custom_config["enableIpAccessLists"] == "false" && length(databricks_ip_access_list.allow) == 0
    error_message = "IP filtering must stay off without a list."
  }
}

run "ip_filtering" {
  command = plan
  variables {
    ip_access_list = ["203.0.113.0/24"]
  }
  assert {
    condition     = databricks_workspace_conf.this.custom_config["enableIpAccessLists"] == "true"
    error_message = "IP filtering must be on when a list is given."
  }
}
