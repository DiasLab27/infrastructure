variable "name_prefix" {
  description = "Prefix used in every resource name, e.g. \"lakehouse-dev\"."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group that receives the network resources."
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

variable "address_space" {
  description = "VNet CIDR, /16 to /24 (Databricks requirement). Must not overlap with peered networks."
  type        = string

  validation {
    condition     = can(cidrhost(var.address_space, 0)) && try(tonumber(split("/", var.address_space)[1]) >= 16 && tonumber(split("/", var.address_space)[1]) <= 24, false)
    error_message = "address_space must be a valid CIDR between /16 and /24."
  }
}

variable "subnet_cidrs" {
  description = "Explicit subnet CIDRs. Any value left null is derived from address_space (1/4 host, 1/4 container, 1/16 private endpoints)."
  type = object({
    host              = optional(string)
    container         = optional(string)
    private_endpoints = optional(string)
  })
  default = {}
}

variable "dns_servers" {
  description = "Custom DNS servers (hub resolvers). Empty = Azure-provided DNS."
  type        = list(string)
  default     = []
}

variable "egress_mode" {
  description = "Outbound path for cluster nodes: \"nat_gateway\" (stable public IP) or \"firewall\" (default route to a hub firewall)."
  type        = string
  default     = "nat_gateway"

  validation {
    condition     = contains(["nat_gateway", "firewall"], var.egress_mode)
    error_message = "egress_mode must be nat_gateway or firewall."
  }
}

variable "firewall_private_ip" {
  description = "Private IP of the hub firewall. Required when egress_mode = \"firewall\"."
  type        = string
  default     = null

  validation {
    condition     = var.egress_mode != "firewall" || var.firewall_private_ip != null
    error_message = "firewall_private_ip is required when egress_mode is \"firewall\"."
  }
}

variable "hub_virtual_network_id" {
  description = "Hub VNet to peer with. Null = no peering. The reverse peering is created by the hub owner."
  type        = string
  default     = null
}
