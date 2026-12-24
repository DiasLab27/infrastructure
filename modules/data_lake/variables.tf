variable "name" {
  description = "Storage account name: globally unique, 3-24 lowercase letters and digits."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{3,24}$", var.name))
    error_message = "Storage account names are 3-24 lowercase letters and digits."
  }
}

variable "resource_group_name" {
  description = "Resource group of the storage account."
  type        = string
}

variable "resource_group_id" {
  description = "Resource group ID, used as scope for the Event Grid role."
  type        = string
}

variable "location" {
  description = "Azure region. Must be the workspace region."
  type        = string
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
  default     = {}
}

variable "replication_type" {
  description = "LRS or ZRS for dev, ZRS / GRS / GZRS for production depending on RPO/RTO."
  type        = string
  default     = "ZRS"

  validation {
    condition     = contains(["LRS", "ZRS", "GRS", "GZRS", "RAGRS", "RAGZRS"], var.replication_type)
    error_message = "Unknown replication type."
  }
}

variable "containers" {
  description = "Containers (file systems) to create."
  type        = set(string)
}

variable "soft_delete_retention_days" {
  description = "Retention of deleted blobs and containers. Blob versioning is NOT available on ADLS Gen2, so this is the safety net."
  type        = number
  default     = 30
}

variable "allowed_ip_ranges" {
  description = "Public IPs or CIDRs allowed through the storage firewall. Keep empty in production."
  type        = list(string)
  default     = []
}

variable "lifecycle_rules" {
  description = "Tiering and expiry rules. Only target raw landing files: never tier or expire a path that holds Delta tables."
  type = map(object({
    prefixes           = list(string)
    cool_after_days    = optional(number)
    cold_after_days    = optional(number)
    archive_after_days = optional(number)
    delete_after_days  = optional(number)
  }))
  default = {}
}

variable "reader_writer_principal_id" {
  description = "Object ID of the Access Connector managed identity used by Unity Catalog."
  type        = string
}

variable "file_events_enabled" {
  description = "Grant the roles Databricks needs to manage file events (Event Grid + queue) for Auto Loader."
  type        = bool
  default     = true
}

variable "private_endpoint_subnet_id" {
  description = "Subnet for the private endpoints."
  type        = string
}

variable "private_dns_zone_ids" {
  description = "Private DNS zone IDs for keys dfs, blob and queue."
  type        = map(string)
}
