provider "illumio-core" {
  pce_host     = var.pce_host
  org_id       = var.org_id
  console_host = var.console_host
  # Credentials (Owner role in the Console) come from the environment:
  # ILLUMIO_API_KEY_USERNAME / ILLUMIO_API_KEY_SECRET
}

resource "illumio-core_console_service_account" "this" {
  for_each = var.service_accounts

  name        = each.key
  description = each.value.description

  dynamic "roles_and_scopes" {
    for_each = each.value.roles
    content {
      role_id = roles_and_scopes.value.role_id
      dynamic "scope" {
        for_each = roles_and_scopes.value.scope
        content {
          type  = scope.value.type
          value = scope.value.value
        }
      }
    }
  }
}

# Workaround 1 – free the key slot taken by the initial key.
# The Console creates a first API key with every service account, and an
# account may hold only two unexpired keys. With the initial key in place,
# create_before_destroy rotation fails with 409 api_key_limit_reached.
# This deletes the initial key once, right after the account was created.
# Credentials are read from the environment, so they never reach the state.
resource "terraform_data" "drop_initial_key" {
  for_each = var.service_accounts

  triggers_replace = illumio-core_console_service_account.this[each.key].id

  provisioner "local-exec" {
    interpreter = ["/bin/sh", "-c"]
    command     = <<-EOT
      code=$(curl -s -o /dev/null -w '%%{http_code}' -X DELETE \
        -u "$ILLUMIO_API_KEY_USERNAME:$ILLUMIO_API_KEY_SECRET" \
        "$CONSOLE/api/public/v3/service_accounts/$SA/api_keys?key_ids=$KEY")
      case "$code" in
        2*|404) exit 0 ;;
        *) echo "deleting initial key $KEY of $SA failed: HTTP $code" >&2; exit 1 ;;
      esac
    EOT
    environment = {
      CONSOLE = trimsuffix(var.console_host, "/")
      SA      = illumio-core_console_service_account.this[each.key].id
      KEY     = illumio-core_console_service_account.this[each.key].key_id
    }
  }
}

resource "time_rotating" "key" {
  for_each = var.service_accounts

  rotation_days = each.value.rotation_days
}

# Workaround 2 – a rotation that failed is retried.
# The key resource has no trigger attribute, and replace_triggered_by loses a
# rotation whose create failed (the trigger is already updated, the next plan
# shows no changes). expires_in_seconds is ForceNew and only stored once the
# new key exists, so deriving it from the rotation timestamp makes every
# rotation a pending change until it succeeds. Keys live up to 1 h shorter.
resource "illumio-core_console_service_account_api_key" "this" {
  for_each = var.service_accounts

  service_account_id = illumio-core_console_service_account.this[each.key].id
  expires_in_seconds = var.key_lifetime_seconds - (time_rotating.key[each.key].unix % 3600) - 1

  depends_on = [terraform_data.drop_initial_key]

  lifecycle {
    create_before_destroy = true
  }
}
