# Read by: 30-workspace
databricks_account_id = "00000000-0000-0000-0000-000000000000" # CHANGE_ME
# azure_tenant_id = "<tenant ID>" # needed if you sign in as a guest or with a personal account
metastore_id = null # only if the workspace is not attached to a metastore automatically

serverless_private_connectivity = { enabled = true }

admin_groups = ["platform-admins"]
user_groups  = ["data-engineers", "data-analysts"]

# From: scripts/tf.sh global 00-bootstrap output identities (prod-data)
data_deployer_application_id = null

secret_reader_groups = ["data-engineers"]
secrets_schema       = { catalog = "lakehouse_prod", name = "secrets" }

catalogs = {
  lakehouse_prod = {
    comment = "lakehouse, prod"
    grants = {
      "data-engineers" = ["USE_CATALOG", "CREATE_SCHEMA"]
      "data-analysts"  = ["USE_CATALOG"]
    }
    schemas = {
      bronze = {
        managed_container = "bronze"
        grants            = { "data-engineers" = ["USE_SCHEMA", "SELECT", "MODIFY", "CREATE_TABLE", "READ_VOLUME", "WRITE_VOLUME"] }
        volumes = {
          # Landing zone: read files from /Volumes/<catalog>/bronze/landing
          landing = { container = "bronze", path = "raw" }
        }
      }
      silver = {
        managed_container = "silver"
        grants = {
          "data-engineers" = ["USE_SCHEMA", "SELECT", "MODIFY", "CREATE_TABLE", "CREATE_FUNCTION"]
        }
      }
      gold = {
        managed_container = "gold"
        grants = {
          "data-engineers" = ["USE_SCHEMA", "SELECT", "MODIFY", "CREATE_TABLE", "CREATE_FUNCTION"]
          "data-analysts"  = ["USE_SCHEMA", "SELECT"]
        }
      }
    }
  }
}

cluster_policies = {
  personal_groups = ["data-engineers"]
  shared_groups   = ["data-engineers"]
  job_groups      = ["data-engineers"]
}

sql_warehouses = {
  analytics = { use_groups = ["data-engineers", "data-analysts"] }
}

bundle_variables = {
  catalog_name    = "lakehouse_prod"
  storage_account = "$storage_account_name"
  warehouse_id    = "$sql_warehouse:analytics"
}

# Metastore-wide, so set in one environment only. billing is always on.
system_schemas = ["access", "compute", "lakeflow", "query"]
