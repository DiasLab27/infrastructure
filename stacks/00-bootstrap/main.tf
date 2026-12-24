data "azurerm_client_config" "current" {}

locals {
  tags = merge(var.tags, { Project = var.project, ManagedBy = "terraform", Stack = "bootstrap" })

  # Whoever runs the bootstrap must be able to migrate its own state.
  state_admins = merge({ bootstrap-operator = data.azurerm_client_config.current.object_id }, var.state_admin_principal_ids)
}

resource "azurerm_resource_group" "this" {
  name     = "rg-${var.project}-tfstate"
  location = var.location
  tags     = local.tags
}

# ---------------------------------------------------------------------------
# Terraform state: one container per environment, so access is separated too
# ---------------------------------------------------------------------------
resource "azurerm_storage_account" "state" {
  name                = var.state_storage_account_name
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  tags                = local.tags

  account_tier                      = "Standard"
  account_replication_type          = "GRS"
  shared_access_key_enabled         = false
  default_to_oauth_authentication   = true
  local_user_enabled                = false
  allow_nested_items_to_be_public   = false
  cross_tenant_replication_enabled  = false
  https_traffic_only_enabled        = true
  min_tls_version                   = "TLS1_2"
  infrastructure_encryption_enabled = true

  blob_properties {
    versioning_enabled = true # restore a previous state after a bad apply

    delete_retention_policy {
      days = 90
    }
    container_delete_retention_policy {
      days = 90
    }
  }

  # Azure does not return the default "Allow" rules: declaring them would show a change on every plan.
  dynamic "network_rules" {
    for_each = length(var.allowed_ip_ranges) > 0 ? [1] : []
    content {
      default_action = "Deny"
      bypass         = ["AzureServices"]
      ip_rules       = var.allowed_ip_ranges
    }
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "azurerm_storage_container" "state" {
  for_each = toset(concat(["global"], keys(var.environments)))

  name                  = each.value
  storage_account_id    = azurerm_storage_account.state.id
  container_access_type = "private"
}

resource "azurerm_role_assignment" "state_admin" {
  for_each = local.state_admins

  scope                = azurerm_storage_account.state.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = each.value
}

# ---------------------------------------------------------------------------
# Deployment identities: no password, trusted through workload identity federation
#   <env>-infra : runs Terraform          <env>-data : deploys Databricks bundles
# ---------------------------------------------------------------------------
locals {
  identities = merge(
    { for env in keys(var.environments) : "${env}-infra" => env },
    { for env in keys(var.environments) : "${env}-data" => env },
  )

  federated_credentials = merge([
    for env, e in var.environments : merge(
      { for name, c in e.infra_credentials : "${env}-infra-${name}" => merge(c, { identity = "${env}-infra" }) },
      { for name, c in e.data_credentials : "${env}-data-${name}" => merge(c, { identity = "${env}-data" }) },
    )
  ]...)
}

resource "azurerm_user_assigned_identity" "deployer" {
  for_each = local.identities

  name                = "id-${var.project}-${each.key}"
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  tags                = merge(local.tags, { Environment = each.value })
}

resource "azurerm_federated_identity_credential" "ci" {
  for_each = local.federated_credentials

  name                      = each.key
  user_assigned_identity_id = azurerm_user_assigned_identity.deployer[each.value.identity].id
  issuer                    = each.value.issuer
  subject                   = each.value.subject
  audience                  = ["api://AzureADTokenExchange"]
}

resource "azurerm_role_assignment" "state_infra" {
  for_each = var.environments

  scope                = azurerm_storage_container.state[each.key].id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.deployer["${each.key}-infra"].principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "contributor" {
  for_each = var.environments

  scope                = "/subscriptions/${each.value.subscription_id}"
  role_definition_name = "Contributor"
  principal_id         = azurerm_user_assigned_identity.deployer["${each.key}-infra"].principal_id
  principal_type       = "ServicePrincipal"
}

# The infra identity may assign roles, but only the ones this framework uses.
# Without the condition it could make itself Owner.
locals {
  delegable_roles = [
    "Storage Blob Data Contributor",
    "Storage Queue Data Contributor",
    "Storage Account Contributor",
    "EventGrid EventSubscription Contributor",
    "Key Vault Secrets User",
    "Key Vault Secrets Officer",
  ]
  delegable_role_guids = join(", ", [for r in data.azurerm_role_definition.delegable : r.role_definition_id])
}

data "azurerm_role_definition" "delegable" {
  for_each = toset(local.delegable_roles)
  name     = each.value
}

resource "azurerm_role_assignment" "role_administrator" {
  for_each = var.environments

  scope                = "/subscriptions/${each.value.subscription_id}"
  role_definition_name = "Role Based Access Control Administrator"
  principal_id         = azurerm_user_assigned_identity.deployer["${each.key}-infra"].principal_id
  principal_type       = "ServicePrincipal"
  condition_version    = "2.0"
  condition            = <<-EOT
    (
     (
      !(ActionMatches{'Microsoft.Authorization/roleAssignments/write'})
     )
     OR
     (
      @Request[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAnyValues:GuidEquals {${local.delegable_role_guids}}
     )
    )
    AND
    (
     (
      !(ActionMatches{'Microsoft.Authorization/roleAssignments/delete'})
     )
     OR
     (
      @Resource[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAnyValues:GuidEquals {${local.delegable_role_guids}}
     )
    )
  EOT
}

# Contributor cannot manage locks; the platform stack puts delete locks on production.
resource "azurerm_role_definition" "lock_operator" {
  for_each = toset([for e in var.environments : e.subscription_id])

  name        = "${var.project}-lock-operator-${substr(each.value, 0, 8)}"
  scope       = "/subscriptions/${each.value}"
  description = "Create and remove management locks (Terraform)."

  permissions {
    actions = ["Microsoft.Authorization/locks/*"]
  }

  assignable_scopes = ["/subscriptions/${each.value}"]
}

resource "azurerm_role_assignment" "lock_operator" {
  for_each = var.environments

  scope              = "/subscriptions/${each.value.subscription_id}"
  role_definition_id = azurerm_role_definition.lock_operator[each.value.subscription_id].role_definition_resource_id
  principal_id       = azurerm_user_assigned_identity.deployer["${each.key}-infra"].principal_id
  principal_type     = "ServicePrincipal"
}
