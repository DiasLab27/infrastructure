terraform {
  required_version = ">= 1.9.0"

  required_providers {
    databricks = {
      source  = "databricks/databricks"
      version = "~> 1.149"
      # Every resource here is an account-level API
      configuration_aliases = [databricks.account]
    }
  }
}
