variable "name_prefix" {
  description = "Prefix used in every resource name."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group of the monitoring resources."
  type        = string
}

variable "resource_group_id" {
  description = "Resource group watched by the deletion alert."
  type        = string
}

variable "subscription_id" {
  description = "Subscription GUID that carries the budget."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
  default     = {}
}

variable "log_analytics_workspace_id" {
  description = "Central Log Analytics workspace. Null = create one."
  type        = string
  default     = null
}

variable "log_retention_days" {
  description = "Retention of the created Log Analytics workspace (30-730)."
  type        = number
  default     = 30
}

variable "diagnostic_targets" {
  description = "Label => resource to log. Set category_groups for resources that support them, categories otherwise."
  type = map(object({
    resource_id     = string
    category_groups = optional(set(string), [])
    categories      = optional(set(string), [])
  }))
}

variable "alert_emails" {
  description = "Recipients of deletion and budget alerts. Prefer a team mailbox."
  type        = list(string)
  default     = []
}

variable "monthly_budget" {
  description = "Monthly budget in the billing currency. Null = no budget."
  type        = number
  default     = null

  validation {
    condition     = var.monthly_budget == null || length(var.alert_emails) > 0
    error_message = "A budget needs at least one address in alert_emails."
  }
}

variable "budget_resource_group_names" {
  description = "Resource groups covered by the budget. Include the Databricks managed one: cluster VMs are billed there."
  type        = list(string)
  default     = []
}
