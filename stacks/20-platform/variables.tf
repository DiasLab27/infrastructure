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
# Platform: envs/<env>/platform.tfvars
# ---------------------------------------------------------------------------
variable "subscription_id" {
  description = "Subscription of this environment."
  type        = string
}

variable "unique_suffix" {
  description = "Suffix (2-4 characters) making storage and Key Vault names globally unique. Null = derived from the subscription, project and environment."
  type        = string
  default     = null

  validation {
    condition     = var.unique_suffix == null || can(regex("^[a-z0-9]{2,4}$", var.unique_suffix))
    error_message = "unique_suffix: 2-4 lowercase letters or digits."
  }
}

variable "network" {
  description = "VNet created for this environment. Ignored when existing_network is set."
  type = object({
    address_space          = optional(string, "10.10.0.0/20")
    subnet_cidrs           = optional(object({ host = optional(string), container = optional(string), private_endpoints = optional(string) }), {})
    dns_servers            = optional(list(string), [])
    egress_mode            = optional(string, "nat_gateway")
    firewall_private_ip    = optional(string)
    hub_virtual_network_id = optional(string)
  })
  default = {}
}

variable "existing_network" {
  description = "Use a VNet supplied by a network team. Subnets must be delegated to Microsoft.Databricks/workspaces and have an NSG and an outbound route."
  type = object({
    vnet_id                    = string
    host_subnet_name           = string
    container_subnet_name      = string
    host_subnet_id             = string
    container_subnet_id        = string
    private_endpoint_subnet_id = string
  })
  default = null
}

variable "existing_private_dns_zone_ids" {
  description = "Central private DNS zones, by key: dfs, blob, queue, vault, databricks. Missing keys are created here."
  type        = map(string)
  default     = {}

  validation {
    condition     = length(setsubtract(keys(var.existing_private_dns_zone_ids), ["dfs", "blob", "queue", "vault", "databricks"])) == 0
    error_message = "Allowed keys: dfs, blob, queue, vault, databricks."
  }
}

variable "workspace" {
  description = "Workspace exposure and compliance options."
  type = object({
    public_network_access_enabled           = optional(bool, true)
    private_link_enabled                    = optional(bool, false)
    browser_authentication_endpoint_enabled = optional(bool, false)
    compliance_security_profile_standards   = optional(set(string), [])
  })
  default = {}
}

variable "data_lake" {
  description = "Data lake options. unity-catalog is always added: it holds managed tables."
  type = object({
    containers                 = optional(set(string), ["bronze", "silver", "gold"])
    replication_type           = optional(string, "ZRS")
    soft_delete_retention_days = optional(number, 30)
    file_events_enabled        = optional(bool, true)
    allowed_ip_ranges          = optional(list(string), [])
    lifecycle_rules = optional(map(object({
      prefixes           = list(string)
      cool_after_days    = optional(number)
      cold_after_days    = optional(number)
      archive_after_days = optional(number)
      delete_after_days  = optional(number)
    })), {})
  })
  default = {}
}

variable "key_vault" {
  description = <<-EOT
    integration:
      unity_catalog = secrets governed by Unity Catalog, RBAC vault (recommended)
      secret_scope  = workspace secret scope, access-policy vault (needed for {{secrets/...}} in Spark conf)
      none          = vault without Databricks access
  EOT
  type = object({
    integration                   = optional(string, "unity_catalog")
    purge_protection_enabled      = optional(bool, true)
    allowed_ip_ranges             = optional(list(string), [])
    secrets_officer_principal_ids = optional(map(string), {})
  })
  default = {}

  validation {
    condition     = contains(["unity_catalog", "secret_scope", "none"], var.key_vault.integration)
    error_message = "key_vault.integration must be unity_catalog, secret_scope or none."
  }

  validation {
    condition     = !var.is_production || var.key_vault.purge_protection_enabled
    error_message = "Production requires purge protection on the Key Vault."
  }
}

variable "monitoring" {
  description = "Logs, alerts and budget."
  type = object({
    log_analytics_workspace_id = optional(string)
    log_retention_days         = optional(number, 30)
    alert_emails               = optional(list(string), [])
    monthly_budget             = optional(number)
  })
  default = {}

  validation {
    condition     = !var.is_production || length(var.monitoring.alert_emails) > 0
    error_message = "Production requires at least one address in monitoring.alert_emails."
  }
}

variable "delete_locks_enabled" {
  description = "CanNotDelete locks on storage, Key Vault and workspace. Null = follows is_production."
  type        = bool
  default     = null
}
