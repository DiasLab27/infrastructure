variable "project" {
  description = "Short project code, 2-10 lowercase letters or digits. Must match envs/*/common.tfvars."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,9}$", var.project))
    error_message = "project: 2-10 lowercase letters or digits, starting with a letter."
  }
}

variable "location" {
  description = "Azure region of the Terraform state and deployment identities."
  type        = string
}

variable "subscription_id" {
  description = "Subscription hosting the Terraform state and the deployment identities."
  type        = string
}

variable "state_storage_account_name" {
  description = "Globally unique name of the state storage account (3-24 lowercase letters and digits)."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{3,24}$", var.state_storage_account_name))
    error_message = "Storage account names are 3-24 lowercase letters and digits."
  }
}

variable "environments" {
  description = <<-EOT
    Environment name => subscription it is deployed to, and the CI trusts of its two identities.
    issuer and subject are displayed by Azure DevOps when you create a workload identity service connection.
    Leave the credentials empty on the first run, then fill them in and run again.
  EOT
  type = map(object({
    subscription_id   = string
    infra_credentials = optional(map(object({ issuer = string, subject = string })), {})
    data_credentials  = optional(map(object({ issuer = string, subject = string })), {})
  }))

  validation {
    condition     = alltrue([for name in keys(var.environments) : can(regex("^[a-z][a-z0-9]{1,7}$", name)) && name != "global"])
    error_message = "Environment names are 2-8 lowercase letters or digits (\"global\" is reserved)."
  }
}

variable "state_admin_principal_ids" {
  description = "Label => object ID of people or groups allowed to run Terraform by hand on every environment."
  type        = map(string)
  default     = {}
}

variable "allowed_ip_ranges" {
  description = "If not empty, only these public IPs reach the state account. Microsoft-hosted agents have changing IPs: use it only with self-hosted runners."
  type        = list(string)
  default     = []
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
  default     = {}
}
