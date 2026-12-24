variable "name_prefix" {
  description = "Prefix of metastore-wide names (credentials, external locations), e.g. \"lakehouse-dev\"."
  type        = string
}

variable "access_connector_id" {
  description = "Azure resource ID of the Access Connector used to reach the data lake."
  type        = string
}

variable "container_urls" {
  description = "Container name => abfss:// URL. One external location is created per container."
  type        = map(string)
}

variable "file_events_enabled" {
  description = "Let Databricks manage file events on the external locations (faster Auto Loader discovery)."
  type        = bool
  default     = true
}

variable "default_managed_container" {
  description = "Container holding catalog managed storage."
  type        = string
  default     = "unity-catalog"
}

variable "force_destroy" {
  description = "Allow catalogs and schemas that still contain tables to be destroyed. Never true in production."
  type        = bool
  default     = false
}

variable "catalogs" {
  description = <<-EOT
    Catalogs to create. Grants are authoritative: a principal removed here loses its access, and grants
    made by hand are reverted. Principals are account group names; privileges use the API form (USE_CATALOG).
  EOT
  type = map(object({
    comment        = optional(string)
    owner          = optional(string)
    isolation_mode = optional(string, "ISOLATED")
    grants         = optional(map(set(string)), {})
    schemas = optional(map(object({
      comment           = optional(string)
      managed_container = optional(string)
      grants            = optional(map(set(string)), {})
      volumes = optional(map(object({
        comment   = optional(string)
        container = optional(string)
        path      = optional(string)
        grants    = optional(map(set(string)), {})
      })), {})
    })), {})
  }))

  validation {
    condition     = alltrue([for c in var.catalogs : contains(["ISOLATED", "OPEN"], c.isolation_mode)])
    error_message = "isolation_mode must be ISOLATED (this workspace only) or OPEN (all workspaces of the metastore)."
  }

  validation {
    condition = alltrue(flatten([
      for c in var.catalogs : [for s in c.schemas : [for v in s.volumes : (v.container == null) == (v.path == null)]]
    ]))
    error_message = "An external volume needs both container and path; a managed volume needs neither."
  }
}

variable "external_location_grants" {
  description = "Container name => principal => privileges (READ_FILES, WRITE_FILES, CREATE_EXTERNAL_TABLE, CREATE_EXTERNAL_VOLUME, ...)."
  type        = map(map(set(string)))
  default     = {}

  validation {
    condition     = length(setsubtract(keys(var.external_location_grants), keys(var.container_urls))) == 0
    error_message = "external_location_grants refers to a container that does not exist."
  }
}

variable "deployer_application_id" {
  description = "Application (client) ID of the identity deploying Declarative Automation Bundles. Gets build rights on every catalog and external location. Null = none."
  type        = string
  default     = null
}

variable "key_vault" {
  description = "Expose a Key Vault to Unity Catalog through a service credential. Null = disabled."
  type = object({
    vault_name          = string
    access_connector_id = string
    secrets_schema      = optional(object({ catalog = string, name = string, readers = optional(set(string), []) }))
  })
  default = null
}
