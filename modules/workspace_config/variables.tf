variable "tags" {
  description = "Cost-allocation tags forced on every cluster and SQL warehouse."
  type        = map(string)
  default     = {}
}

variable "admin_groups" {
  description = "Account groups that administer the workspace."
  type        = set(string)
  default     = []
}

variable "user_groups" {
  description = "Account groups that can use the workspace."
  type        = set(string)
  default     = []
}

variable "service_principal_application_ids" {
  description = "Label => application ID of account service principals allowed in the workspace."
  type        = map(string)
  default     = {}
}

variable "disable_legacy_features" {
  description = "Disable DBFS root/mounts and direct Hive metastore access. Keep true unless you migrate an old workspace."
  type        = bool
  default     = true
}

variable "workspace_conf" {
  description = "Extra workspace settings, merged over the secure defaults."
  type        = map(string)
  default     = {}
}

variable "ip_access_list" {
  description = "Public CIDRs allowed to reach the workspace. Empty = no filtering. Include the CI runners and your own IP, or you lock yourself out."
  type        = list(string)
  default     = []
}

variable "secret_scope" {
  description = "Key Vault-backed secret scope. The vault must use access policies, not RBAC. Null = none."
  type = object({
    name          = string
    key_vault_id  = string
    key_vault_uri = string
    reader_groups = optional(set(string), [])
  })
  default = null
}

variable "system_schemas" {
  description = "System table schemas to enable (access, compute, lakeflow, query, ...). Metastore-wide: declare them in ONE environment only. billing is always on."
  type        = set(string)
  default     = []
}

variable "cluster_policies" {
  description = "Limits of the built-in cluster policies."
  type = object({
    allowed_node_types    = optional(list(string), ["Standard_D4ds_v5", "Standard_D8ds_v5", "Standard_E4ds_v5", "Standard_E8ds_v5"])
    max_workers           = optional(number, 4)
    max_job_workers       = optional(number, 10)
    autotermination       = optional(number, 15)
    max_autotermination   = optional(number, 60)
    clusters_per_user     = optional(number, 1)
    spot_jobs             = optional(bool, true)
    personal_groups       = optional(set(string), [])
    shared_groups         = optional(set(string), [])
    job_groups            = optional(set(string), [])
    job_service_principal = optional(set(string), [])
  })
  default = {}
}

variable "extra_cluster_policies" {
  description = "Additional policies: name => { definition = JSON string, groups }."
  type = map(object({
    definition = string
    groups     = optional(set(string), [])
  }))
  default = {}

  validation {
    condition     = alltrue([for p in var.extra_cluster_policies : can(jsondecode(p.definition))])
    error_message = "definition must be valid JSON."
  }
}

variable "sql_warehouses" {
  description = "SQL warehouses to create."
  type = map(object({
    size           = optional(string, "2X-Small")
    min_clusters   = optional(number, 1)
    max_clusters   = optional(number, 1)
    auto_stop_mins = optional(number, 10)
    serverless     = optional(bool, true)
    use_groups     = optional(set(string), [])
    monitor_groups = optional(set(string), [])
  }))
  default = {}
}
