# ---------------------------------------------------------------------------
# Who can enter the workspace
# ---------------------------------------------------------------------------
resource "databricks_permission_assignment" "admins" {
  for_each = var.admin_groups

  group_name  = each.value
  permissions = ["ADMIN"]
}

resource "databricks_permission_assignment" "users" {
  for_each = setsubtract(var.user_groups, var.admin_groups)

  group_name  = each.value
  permissions = ["USER"]
}

resource "databricks_permission_assignment" "service_principals" {
  for_each = var.service_principal_application_ids

  service_principal_name = each.value
  permissions            = ["USER"]
}

# ---------------------------------------------------------------------------
# Hardening
# ---------------------------------------------------------------------------
resource "databricks_workspace_conf" "this" {
  custom_config = merge(
    {
      maxTokenLifetimeDays  = "90"
      enableDbfsFileBrowser = "false"
      enableWebTerminal     = "false"
    },
    var.workspace_conf,
    { enableIpAccessLists = tostring(length(var.ip_access_list) > 0) },
  )

  # The allow list must exist before filtering is switched on.
  depends_on = [databricks_ip_access_list.allow]
}

resource "databricks_ip_access_list" "allow" {
  count = length(var.ip_access_list) > 0 ? 1 : 0

  label        = "terraform-allow"
  list_type    = "ALLOW"
  ip_addresses = var.ip_access_list
}

resource "databricks_disable_legacy_dbfs_setting" "this" {
  count = var.disable_legacy_features ? 1 : 0

  disable_legacy_dbfs {
    value = true
  }
}

resource "databricks_disable_legacy_access_setting" "this" {
  count = var.disable_legacy_features ? 1 : 0

  disable_legacy_access {
    value = true
  }
}

# ---------------------------------------------------------------------------
# Secrets
# ---------------------------------------------------------------------------
resource "databricks_secret_scope" "key_vault" {
  count = var.secret_scope == null ? 0 : 1

  name = var.secret_scope.name

  keyvault_metadata {
    resource_id = var.secret_scope.key_vault_id
    dns_name    = var.secret_scope.key_vault_uri
  }
}

resource "databricks_secret_acl" "readers" {
  for_each = var.secret_scope == null ? toset([]) : var.secret_scope.reader_groups

  scope      = databricks_secret_scope.key_vault[0].name
  principal  = each.value
  permission = "READ"

  depends_on = [databricks_permission_assignment.admins, databricks_permission_assignment.users]
}

resource "databricks_system_schema" "this" {
  for_each = var.system_schemas

  schema = each.value
}

# ---------------------------------------------------------------------------
# Compute policies: the only way for non-admins to create classic compute
# ---------------------------------------------------------------------------
locals {
  policy_base = merge(
    {
      "spark_version" = { type = "unlimited", defaultValue = "auto:latest-lts" }
      "node_type_id" = {
        type         = "allowlist"
        values       = var.cluster_policies.allowed_node_types
        defaultValue = var.cluster_policies.allowed_node_types[0]
      }
      "driver_node_type_id" = {
        type         = "allowlist"
        values       = var.cluster_policies.allowed_node_types
        defaultValue = var.cluster_policies.allowed_node_types[0]
      }
    },
    { for key, value in var.tags : "custom_tags.${key}" => { type = "fixed", value = value } },
  )

  policy_interactive = {
    "cluster_type" = { type = "fixed", value = "all-purpose" }
    "autotermination_minutes" = {
      type         = "range"
      minValue     = 10
      maxValue     = var.cluster_policies.max_autotermination
      defaultValue = var.cluster_policies.autotermination
    }
  }

  cluster_policies = merge(
    {
      "personal" = {
        max_clusters_per_user = var.cluster_policies.clusters_per_user
        groups                = var.cluster_policies.personal_groups
        service_principals    = toset([])
        definition = jsonencode(merge(local.policy_base, local.policy_interactive, {
          "data_security_mode"                          = { type = "fixed", value = "SINGLE_USER" }
          "num_workers"                                 = { type = "fixed", value = 0 }
          "spark_conf.spark.master"                     = { type = "fixed", value = "local[*, 4]" }
          "custom_tags.ResourceClass"                   = { type = "fixed", value = "SingleNode" }
          "azure_attributes.availability"               = { type = "fixed", value = "ON_DEMAND_AZURE" }
          "spark_conf.spark.databricks.cluster.profile" = { type = "fixed", value = "singleNode" }
        }))
      }
      "shared" = {
        max_clusters_per_user = var.cluster_policies.clusters_per_user
        groups                = var.cluster_policies.shared_groups
        service_principals    = toset([])
        definition = jsonencode(merge(local.policy_base, local.policy_interactive, {
          "data_security_mode"    = { type = "fixed", value = "USER_ISOLATION" }
          "autoscale.min_workers" = { type = "fixed", value = 1 }
          "autoscale.max_workers" = { type = "range", maxValue = var.cluster_policies.max_workers, defaultValue = min(2, var.cluster_policies.max_workers) }
        }))
      }
      "jobs" = {
        max_clusters_per_user = null
        groups                = var.cluster_policies.job_groups
        service_principals    = var.cluster_policies.job_service_principal
        definition = jsonencode(merge(local.policy_base, {
          "cluster_type"                     = { type = "fixed", value = "job" }
          "data_security_mode"               = { type = "allowlist", values = ["SINGLE_USER", "USER_ISOLATION"], defaultValue = "SINGLE_USER" }
          "num_workers"                      = { type = "range", maxValue = var.cluster_policies.max_job_workers, isOptional = true }
          "autoscale.max_workers"            = { type = "range", maxValue = var.cluster_policies.max_job_workers, isOptional = true }
          "azure_attributes.first_on_demand" = { type = "range", minValue = 1, defaultValue = 1 }
          "azure_attributes.availability" = {
            type         = "allowlist"
            values       = ["ON_DEMAND_AZURE", "SPOT_WITH_FALLBACK_AZURE"]
            defaultValue = var.cluster_policies.spot_jobs ? "SPOT_WITH_FALLBACK_AZURE" : "ON_DEMAND_AZURE"
          }
        }))
      }
    },
    {
      for name, policy in var.extra_cluster_policies : name => {
        max_clusters_per_user = null
        groups                = policy.groups
        service_principals    = toset([])
        definition            = policy.definition
      }
    },
  )
}

resource "databricks_cluster_policy" "this" {
  for_each = local.cluster_policies

  name                  = "terraform-${each.key}"
  definition            = each.value.definition
  max_clusters_per_user = each.value.max_clusters_per_user
}

resource "databricks_permissions" "cluster_policy" {
  for_each = { for name, p in local.cluster_policies : name => p if length(p.groups) + length(p.service_principals) > 0 }

  cluster_policy_id = databricks_cluster_policy.this[each.key].id

  dynamic "access_control" {
    for_each = each.value.groups
    content {
      group_name       = access_control.value
      permission_level = "CAN_USE"
    }
  }

  dynamic "access_control" {
    for_each = each.value.service_principals
    content {
      service_principal_name = access_control.value
      permission_level       = "CAN_USE"
    }
  }

  depends_on = [
    databricks_permission_assignment.admins,
    databricks_permission_assignment.users,
    databricks_permission_assignment.service_principals,
  ]
}

# ---------------------------------------------------------------------------
# SQL warehouses
# ---------------------------------------------------------------------------
resource "databricks_sql_endpoint" "this" {
  for_each = var.sql_warehouses

  name                      = each.key
  cluster_size              = each.value.size
  min_num_clusters          = each.value.min_clusters
  max_num_clusters          = each.value.max_clusters
  auto_stop_mins            = each.value.auto_stop_mins
  warehouse_type            = "PRO"
  enable_serverless_compute = each.value.serverless
  no_wait                   = true

  tags {
    dynamic "custom_tags" {
      for_each = var.tags
      content {
        key   = custom_tags.key
        value = custom_tags.value
      }
    }
  }
}

resource "databricks_permissions" "sql_warehouse" {
  for_each = { for name, w in var.sql_warehouses : name => w if length(w.use_groups) + length(w.monitor_groups) > 0 }

  sql_endpoint_id = databricks_sql_endpoint.this[each.key].id

  dynamic "access_control" {
    for_each = each.value.use_groups
    content {
      group_name       = access_control.value
      permission_level = "CAN_USE"
    }
  }

  dynamic "access_control" {
    for_each = each.value.monitor_groups
    content {
      group_name       = access_control.value
      permission_level = "CAN_MONITOR"
    }
  }

  depends_on = [databricks_permission_assignment.admins, databricks_permission_assignment.users]
}
