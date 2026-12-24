variable "name" {
  description = "Workspace name."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group of the workspace."
  type        = string
}

variable "managed_resource_group_name" {
  description = "Resource group created and locked by Databricks for cluster VMs. Never edit it by hand."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "tags" {
  description = "Tags applied to the workspace (and propagated to cluster VMs)."
  type        = map(string)
  default     = {}
}

variable "network" {
  description = "Output of the network module, or an equivalent object for an existing VNet."
  type = object({
    vnet_id                    = string
    host_subnet_name           = string
    container_subnet_name      = string
    host_subnet_id             = string
    container_subnet_id        = string
    private_endpoint_subnet_id = string
  })
}

variable "public_network_access_enabled" {
  description = "False = the UI and API are reachable only through Private Link. The Terraform runner must then sit in the private network."
  type        = bool
  default     = true

  validation {
    condition     = var.public_network_access_enabled || var.private_link_enabled
    error_message = "public_network_access_enabled = false requires private_link_enabled = true, otherwise nobody can reach the workspace."
  }
}

variable "private_link_enabled" {
  description = "Private Link between clusters (and private users) and the Databricks control plane."
  type        = bool
  default     = false
}

variable "browser_authentication_endpoint_enabled" {
  description = "Create the browser_authentication endpoint used for private SSO. Only ONE per region and private DNS zone."
  type        = bool
  default     = false
}

variable "private_dns_zone_id" {
  description = "privatelink.azuredatabricks.net zone ID. Required with private_link_enabled."
  type        = string
  default     = null
}

variable "compliance_security_profile_standards" {
  description = "Compliance standards (e.g. [\"PCI_DSS\"]). Non-empty enables the compliance security profile: extra cost, and removing a standard recreates the workspace."
  type        = set(string)
  default     = []
}
