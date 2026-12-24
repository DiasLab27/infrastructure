variable "zones" {
  description = "Zones needed: logical key => private DNS zone name."
  type        = map(string)
}

variable "existing_zone_ids" {
  description = "Zones managed centrally (hub): logical key => zone resource ID. These are neither created nor linked here."
  type        = map(string)
  default     = {}
}

variable "resource_group_name" {
  description = "Resource group for the zones created here."
  type        = string
}

variable "virtual_network_id" {
  description = "VNet to link the created zones to."
  type        = string
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
  default     = {}
}
