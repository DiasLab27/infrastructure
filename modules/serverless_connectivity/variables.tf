variable "name" {
  description = "Name of the network connectivity configuration (NCC) to create."
  type        = string
}

variable "location" {
  description = "Azure region, same as the workspace."
  type        = string
}

variable "workspace_id" {
  description = "Numeric workspace ID to attach."
  type        = string
}

variable "existing_ncc_id" {
  description = "Reuse a shared NCC instead of creating one (20 NCCs and 100 private endpoints max per region and account)."
  type        = string
  default     = null
}

variable "private_endpoint_targets" {
  description = "Label => Azure resource and sub-resource reachable from serverless compute."
  type = map(object({
    resource_id = string
    group_id    = string
  }))
}
