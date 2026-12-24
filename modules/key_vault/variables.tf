variable "name" {
  description = "Key Vault name: globally unique, 3-24 characters."
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9-]{1,22}[a-zA-Z0-9]$", var.name))
    error_message = "Key Vault names are 3-24 letters, digits or hyphens, starting with a letter."
  }
}

variable "resource_group_name" {
  description = "Resource group of the Key Vault."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "tenant_id" {
  description = "Entra tenant ID."
  type        = string
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
  default     = {}
}

variable "rbac_authorization_enabled" {
  description = "True = Azure RBAC (recommended). False = access policies, the only model supported by Databricks Key Vault-backed secret scopes."
  type        = bool
  default     = true
}

variable "soft_delete_retention_days" {
  description = "Retention of deleted vaults and secrets (7-90)."
  type        = number
  default     = 90
}

variable "purge_protection_enabled" {
  description = "Blocks permanent deletion before the retention ends. Irreversible once enabled."
  type        = bool
  default     = true
}

variable "allowed_ip_ranges" {
  description = "Public IPs or CIDRs allowed through the firewall."
  type        = list(string)
  default     = []
}

variable "secrets_reader_principal_ids" {
  description = "Label => object ID of identities that read secrets."
  type        = map(string)
  default     = {}
}

variable "secrets_officer_principal_ids" {
  description = "Label => object ID of the group(s) that create and rotate secrets."
  type        = map(string)
  default     = {}
}

variable "private_endpoint_subnet_id" {
  description = "Subnet for the private endpoint."
  type        = string
}

variable "private_dns_zone_id" {
  description = "privatelink.vaultcore.azure.net zone ID."
  type        = string
}
