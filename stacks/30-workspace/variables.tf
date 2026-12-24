# ---------------------------------------------------------------------------
# Common to 20-platform and 30-workspace: envs/<env>/common.tfvars
# ---------------------------------------------------------------------------
variable "project" {
  description = "Short project code, 2-10 lowercase letters or digits. Part of every resource name."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,9}$", var.project))
    error_message = "project: 2-10 lowercase letters or digits, starting with a letter."
  }
}

variable "environment" {
  description = "Environment name, 2-8 lowercase letters or digits (dev, uat, staging, prod...)."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,7}$", var.environment)) && var.environment != "global"
    error_message = "environment: 2-8 lowercase letters or digits, starting with a letter; \"global\" is reserved."
  }
}

variable "is_production" {
  description = "Turns on deletion protection and forbids destructive options."
  type        = bool
}

variable "location" {
  description = "Azure region for compute AND storage, e.g. westeurope."
  type        = string
}

variable "owner" {
  description = "Team accountable for the platform (tag)."
  type        = string
}

variable "cost_center" {
  description = "Cost centre (tag)."
  type        = string
}

variable "data_classification" {
  description = "Highest classification of the data stored (tag)."
  type        = string
  default     = "internal"

  validation {
    condition     = contains(["public", "internal", "confidential", "restricted"], var.data_classification)
    error_message = "data_classification must be public, internal, confidential or restricted."
  }
}

variable "extra_tags" {
  description = "Additional tags."
  type        = map(string)
  default     = {}
}

# ---------------------------------------------------------------------------
# Workspace: envs/<env>/workspace.tfvars
# ---------------------------------------------------------------------------
variable "state_backend" {
  description = "Location of the platform state. Filled by scripts/tf.sh from envs/<env>/backend.hcl."
  type = object({
    subscription_id      = string
    resource_group_name  = string
    storage_account_name = string
    container_name       = string
  })
}

variable "azure_tenant_id" {
  description = "Entra tenant ID (az account show --query tenantId -o tsv). Set it when you sign in as a guest or with a personal Microsoft account: otherwise the account-level provider asks for a token in the wrong tenant (AADSTS70011)."
  type        = string
  default     = null
}

variable "databricks_auth_type" {
  description = "Provider authentication. Fixed so a local ~/.databrickscfg profile is never picked up by accident."
  type        = string
  default     = "azure-cli"
}

variable "databricks_account_id" {
  description = "Databricks account ID. Required with metastore_id or serverless_private_connectivity."
  type        = string
  default     = null
}

variable "metastore_id" {
  description = "Metastore to attach. Null = the workspace already gets the regional metastore automatically (accounts created since November 2023)."
  type        = string
  default     = null

  validation {
    condition     = var.metastore_id == null || var.databricks_account_id != null
    error_message = "metastore_id requires databricks_account_id."
  }
}

variable "serverless_private_connectivity" {
  description = "Private endpoints from serverless compute to the data lake. The storage firewall blocks serverless compute without it."
  type = object({
    enabled         = optional(bool, true)
    existing_ncc_id = optional(string)
  })
  default = {}

  validation {
    condition     = !var.serverless_private_connectivity.enabled || var.databricks_account_id != null
    error_message = "serverless_private_connectivity requires databricks_account_id."
  }
}

variable "admin_groups" {
  description = "Account groups administering the workspace."
  type        = set(string)
  default     = []
}

variable "user_groups" {
  description = "Account groups using the workspace."
  type        = set(string)
  default     = []
}

variable "data_deployer_application_id" {
  description = "Client ID of the identity deploying bundles (bootstrap output <env>-data). Null = none."
  type        = string
  default     = null
}

variable "catalogs" {
  description = "Catalogs, schemas, volumes and grants. See modules/unity_catalog/variables.tf for the full type."
  type        = any
  default     = {}
}

variable "external_location_grants" {
  description = "Container => principal => privileges."
  type        = map(map(set(string)))
  default     = {}
}

variable "secret_scope_name" {
  description = "Name of the secret scope when key_vault.integration = \"secret_scope\"."
  type        = string
  default     = "key-vault"
}

variable "secret_reader_groups" {
  description = "Groups allowed to read secrets, in either integration mode."
  type        = set(string)
  default     = []
}

variable "secrets_schema" {
  description = "catalog and name of the schema exposing Key Vault when key_vault.integration = \"unity_catalog\". Null = connection only."
  type        = object({ catalog = string, name = string })
  default     = null
}

variable "disable_legacy_features" {
  description = "Disable DBFS root/mounts and direct Hive metastore access."
  type        = bool
  default     = true
}

variable "workspace_conf" {
  description = "Extra workspace settings."
  type        = map(string)
  default     = {}
}

variable "ip_access_list" {
  description = "Public CIDRs allowed to reach the workspace. Empty = no filtering."
  type        = list(string)
  default     = []
}

variable "system_schemas" {
  description = "System schemas to enable. Metastore-wide: set it in one environment only."
  type        = set(string)
  default     = []
}

variable "cluster_policies" {
  description = "Limits and audiences of the built-in cluster policies. See modules/workspace_config/variables.tf."
  type        = any
  default     = {}
}

variable "extra_cluster_policies" {
  description = "Additional cluster policies: name => { definition (JSON), groups }."
  type        = any
  default     = {}
}

variable "sql_warehouses" {
  description = "SQL warehouses. See modules/workspace_config/variables.tf."
  type        = any
  default     = {}
}

variable "bundle_variables" {
  description = "Bundle variable => literal value, or \"$storage_account_name\", \"$sql_warehouse:<name>\", \"$cluster_policy:<name>\", \"$secret_scope\"."
  type        = map(string)
  default     = {}
}
