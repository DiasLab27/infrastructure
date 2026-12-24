variable "databricks_account_id" {
  description = "Databricks account ID (account console > user menu)."
  type        = string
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

variable "location" {
  description = "Azure region of the metastore, e.g. westeurope."
  type        = string
}

variable "create_metastore" {
  description = "Create the regional metastore. Keep false if the region already has one (Databricks creates it automatically for recent accounts): only one is allowed per region."
  type        = bool
  default     = false
}

variable "metastore_name" {
  description = "Name of the metastore when create_metastore = true."
  type        = string
  default     = null
}

variable "entra_groups" {
  description = "Group display name => Entra object ID. Membership stays managed in Entra ID. These names are used in every grant."
  type        = map(string)
  default     = {}
}

variable "infra_service_principals" {
  description = "Label => client ID of the Terraform identities. They become metastore admins when the metastore is created here."
  type        = map(string)
  default     = {}
}

variable "data_service_principals" {
  description = "Label => client ID of the bundle deployment identities."
  type        = map(string)
  default     = {}
}
