variable "prefix" {
  description = "Prefix applied to the name of every resource."
  type        = string
  default     = "demo-fedapp"
}

variable "location" {
  description = "Azure region for the Azure resources."
  type        = string
  default     = "uksouth"
}

variable "target_tenant_id" {
  description = "Tenant that should consent to the multitenant application. Leave empty to stay in the home tenant."
  type        = string
  default     = ""
}