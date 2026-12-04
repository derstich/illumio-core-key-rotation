variable "pce_host" {
  description = "PCE URL including port, e.g. https://pce.example.com:443"
  type        = string
}

variable "org_id" {
  description = "PCE organization id"
  type        = number
}

variable "console_host" {
  description = "Illumio Console URL of the tenant, e.g. https://<subdomain>.illumio.ai"
  type        = string
}

variable "key_lifetime_seconds" {
  description = "Lifetime of each API key. At most the tenant's max_expiration_in_seconds (GET /api/public/v3/settings/api_keys); 7776000 = 90 days."
  type        = number
  default     = 7776000

  validation {
    condition     = var.key_lifetime_seconds > 3600
    error_message = "key_lifetime_seconds must be greater than 3600 (up to one hour is subtracted per rotation)."
  }
}

variable "service_accounts" {
  description = <<-EOT
    Service accounts to create, keyed by name. Each gets exactly one
    Terraform-managed API key that is rotated every rotation_days.
    roles: list of { role_id, scope = optional list of { type, value } }.
  EOT
  type = map(object({
    description   = optional(string, "Managed by Terraform")
    rotation_days = optional(number, 30)
    roles = list(object({
      role_id = string
      scope = optional(list(object({
        type  = string
        value = string
      })), [])
    }))
  }))

  validation {
    condition     = alltrue([for sa in values(var.service_accounts) : length(sa.roles) > 0])
    error_message = "Every service account needs at least one role."
  }
}
