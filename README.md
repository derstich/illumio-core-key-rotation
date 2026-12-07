# illumio-core-key-rotation

Create Illumio Console service accounts and rotate their API keys with Terraform, using the
unmodified [`alexgoller/illumio-core`](https://registry.terraform.io/providers/alexgoller/illumio-core)
provider (≥ 2.4).

Companion project: [illumio-core-users-from-file](https://github.com/derstich/illumio-core-users-from-file)
(Console users from a CSV or HCL file).

Each service account in `service_accounts` gets exactly **one** Terraform-managed API key. It is
rotated every `rotation_days`: the new key is created first, the old one is deleted afterwards, so
there is no moment without a valid key.

## Why the workarounds

The provider can create service accounts and keys, but two things break rotation without downtime:

| Problem | Workaround in `main.tf` |
|---|---|
| The Console creates a first API key with every service account, and an account may hold only **2 unexpired keys**. With that initial key kept, `create_before_destroy` needs a third slot and fails with `409 api_key_limit_reached`. | `terraform_data.drop_initial_key` deletes the initial key once, right after the account was created (`DELETE /api/public/v3/service_accounts/{id}/api_keys`). |
| The key resource has no trigger attribute. With `replace_triggered_by`, a rotation whose create failed is lost: the next plan shows *No changes* and the old key stays. | `expires_in_seconds` (which forces a new key) is derived from the rotation timestamp of `time_rotating`. It is stored only once the new key exists, so a failed rotation is planned again until it succeeds. Keys live up to one hour shorter than `key_lifetime_seconds`. |

## Requirements

- Terraform ≥ 1.5, `curl` and `/bin/sh` on the machine that runs Terraform.
- A service account with the **Owner** role in the Illumio Console; its key is used by the provider
  and by the `curl` call.

## Usage

```sh
cp terraform.tfvars.example terraform.tfvars   # fill in pce_host, org_id, console_host, service_accounts
export ILLUMIO_API_KEY_USERNAME=api_xxxxxxxxxxxxxxxxx
export ILLUMIO_API_KEY_SECRET=...
terraform init
terraform apply
```

Run `terraform apply` regularly (e.g. daily from CI). Keys are rotated when their `rotation_days`
have passed.

Read the keys:

```sh
terraform output keys                                   # auth_username, key_id, next rotation
terraform output -json secrets | jq -r '."ci-pipeline"' # secret of one account
```

Rotate one account right now:

```sh
terraform apply -replace='time_rotating.key["ci-pipeline"]'
```

## Variables

| Name | Description |
|---|---|
| `pce_host` | PCE URL with port, e.g. `https://pce.example.com:443` |
| `org_id` | PCE organization id |
| `console_host` | Console URL of the tenant, `https://<subdomain>.illumio.ai` |
| `key_lifetime_seconds` | Key lifetime, default `7776000` (90 days). At most the tenant's `max_expiration_in_seconds`. Keep it well above `rotation_days`. |
| `service_accounts` | Map name → `{ description, rotation_days (default 30), roles = [{ role_id, scope = [{ type, value }] }] }` |

Role ids differ per tenant (e.g. `viewer` vs. `read_only`); list them with the
`illumio-core_console_roles` data source.

## Limitations

- Only service accounts **created by this configuration** are rotated. An existing account usually
  still holds its own key; with the managed key that fills both slots, and rotation fails with 409.
- The provider adopts an existing service account with the same name instead of creating a new one,
  and `terraform destroy` then deletes it. Use names that do not exist yet.
- Expired keys are not replaced automatically. Keep `rotation_days` clearly below the key lifetime.
- Secrets are stored in the Terraform state. Protect the state (remote backend with encryption,
  restricted access).

## License

MIT – see [LICENSE](LICENSE).
