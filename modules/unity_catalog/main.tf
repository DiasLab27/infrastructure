locals {
  deployer_grants = {
    catalog = [
      "USE_CATALOG", "USE_SCHEMA", "CREATE_SCHEMA", "CREATE_TABLE", "CREATE_MATERIALIZED_VIEW",
      "CREATE_FUNCTION", "CREATE_VOLUME", "CREATE_MODEL", "EXECUTE", "MODIFY", "SELECT",
      "READ_VOLUME", "WRITE_VOLUME", "REFRESH",
    ]
    external_location = ["READ_FILES", "WRITE_FILES"]
  }

  catalog_grants = {
    for name, c in var.catalogs : name => merge(
      c.grants,
      var.deployer_application_id == null ? {} : { (var.deployer_application_id) = toset(local.deployer_grants.catalog) },
    )
  }

  location_grants = {
    for container in keys(var.container_urls) : container => merge(
      lookup(var.external_location_grants, container, {}),
      var.deployer_application_id == null ? {} : { (var.deployer_application_id) = toset(local.deployer_grants.external_location) },
    )
  }

  schemas = merge([
    for c_name, c in var.catalogs : {
      for s_name, s in c.schemas : "${c_name}.${s_name}" => merge(s, { catalog = c_name, name = s_name })
    }
  ]...)

  volumes = merge([
    for s_key, s in local.schemas : {
      for v_name, v in s.volumes : "${s_key}.${v_name}" => merge(v, { schema_key = s_key, name = v_name })
    }
  ]...)
}

# ---------------------------------------------------------------------------
# Storage access: managed identity -> storage credential -> external locations
# ---------------------------------------------------------------------------
resource "databricks_storage_credential" "lake" {
  name           = "sc-${var.name_prefix}"
  comment        = "Managed identity of the Access Connector. Managed by Terraform."
  isolation_mode = "ISOLATION_MODE_ISOLATED" # a prod credential must not be usable from dev

  azure_managed_identity {
    access_connector_id = var.access_connector_id
  }
}

resource "databricks_external_location" "this" {
  for_each = var.container_urls

  name               = "loc-${var.name_prefix}-${each.key}"
  url                = each.value
  credential_name    = databricks_storage_credential.lake.name
  comment            = "Container ${each.key}. Managed by Terraform."
  isolation_mode     = "ISOLATION_MODE_ISOLATED"
  enable_file_events = var.file_events_enabled
}

resource "databricks_grants" "external_location" {
  for_each = { for container, grants in local.location_grants : container => grants if length(grants) > 0 }

  external_location = databricks_external_location.this[each.key].id

  dynamic "grant" {
    for_each = each.value
    content {
      principal  = grant.key
      privileges = grant.value
    }
  }
}

# ---------------------------------------------------------------------------
# Catalogs, schemas, volumes
# ---------------------------------------------------------------------------
resource "databricks_catalog" "this" {
  for_each = var.catalogs

  name           = each.key
  comment        = each.value.comment
  owner          = each.value.owner
  isolation_mode = each.value.isolation_mode
  storage_root   = "${databricks_external_location.this[var.default_managed_container].url}${each.key}"
  force_destroy  = var.force_destroy
}

resource "databricks_grants" "catalog" {
  for_each = { for name, grants in local.catalog_grants : name => grants if length(grants) > 0 }

  catalog = databricks_catalog.this[each.key].name

  dynamic "grant" {
    for_each = each.value
    content {
      principal  = grant.key
      privileges = grant.value
    }
  }
}

resource "databricks_schema" "this" {
  for_each = local.schemas

  catalog_name  = databricks_catalog.this[each.value.catalog].name
  name          = each.value.name
  comment       = each.value.comment
  storage_root  = each.value.managed_container == null ? null : "${databricks_external_location.this[each.value.managed_container].url}managed/${each.value.catalog}/${each.value.name}"
  force_destroy = var.force_destroy
}

resource "databricks_grants" "schema" {
  for_each = { for key, s in local.schemas : key => s.grants if length(s.grants) > 0 }

  schema = databricks_schema.this[each.key].id

  dynamic "grant" {
    for_each = each.value
    content {
      principal  = grant.key
      privileges = grant.value
    }
  }
}

resource "databricks_volume" "this" {
  for_each = local.volumes

  catalog_name     = databricks_schema.this[each.value.schema_key].catalog_name
  schema_name      = databricks_schema.this[each.value.schema_key].name
  name             = each.value.name
  comment          = each.value.comment
  volume_type      = each.value.container == null ? "MANAGED" : "EXTERNAL"
  storage_location = each.value.container == null ? null : "${databricks_external_location.this[each.value.container].url}${each.value.path}"
}

resource "databricks_grants" "volume" {
  for_each = { for key, v in local.volumes : key => v.grants if length(v.grants) > 0 }

  volume = databricks_volume.this[each.key].id

  dynamic "grant" {
    for_each = each.value
    content {
      principal  = grant.key
      privileges = grant.value
    }
  }
}

# ---------------------------------------------------------------------------
# Key Vault secrets governed by Unity Catalog (no secret copied, no shared scope)
# ---------------------------------------------------------------------------
resource "databricks_credential" "key_vault" {
  count = var.key_vault == null ? 0 : 1

  name           = "svc-${var.name_prefix}-key-vault"
  purpose        = "SERVICE"
  comment        = "Reads secrets from ${var.key_vault.vault_name}. Managed by Terraform."
  isolation_mode = "ISOLATION_MODE_ISOLATED"

  azure_managed_identity {
    access_connector_id = var.key_vault.access_connector_id
  }
}

resource "databricks_connection" "key_vault" {
  count = var.key_vault == null ? 0 : 1

  name            = "conn-${var.name_prefix}-key-vault"
  connection_type = "AZURE_KEY_VAULT"
  comment         = "Azure Key Vault ${var.key_vault.vault_name}. Managed by Terraform."
  options = {
    vault_name = var.key_vault.vault_name
    credential = databricks_credential.key_vault[0].name
  }
}

resource "databricks_schema" "secrets" {
  count = try(var.key_vault.secrets_schema, null) == null ? 0 : 1

  catalog_name = databricks_catalog.this[var.key_vault.secrets_schema.catalog].name
  name         = var.key_vault.secrets_schema.name
  comment      = "Secrets of ${var.key_vault.vault_name}, read live from Key Vault."

  secret_storage {
    storage_type    = "STORAGE_TYPE_EXTERNAL"
    connection_name = databricks_connection.key_vault[0].name
  }
}

resource "databricks_grants" "secrets" {
  count = length(try(var.key_vault.secrets_schema.readers, [])) > 0 ? 1 : 0

  schema = databricks_schema.secrets[0].id

  dynamic "grant" {
    for_each = var.key_vault.secrets_schema.readers
    content {
      principal  = grant.value
      privileges = ["USE_SCHEMA", "READ_SECRET"]
    }
  }
}
