output "keys" {
  description = "Current API key per service account (without secret)."
  value = {
    for name, k in illumio-core_console_service_account_api_key.this : name => {
      service_account_id = k.service_account_id
      auth_username      = k.auth_username
      key_id             = k.key_id
      created_at         = k.created_at
      next_rotation      = time_rotating.key[name].rotation_rfc3339
    }
  }
}

output "secrets" {
  description = "Secret per service account: terraform output -json secrets"
  value       = { for name, k in illumio-core_console_service_account_api_key.this : name => k.secret }
  sensitive   = true
}
