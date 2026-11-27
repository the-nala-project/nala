# Nala production (infra/envs/prod)

Status 2026-11-27: **live with the real public app.** https://yachtpedigree.com and www serve the console in public mode (image ghcr.io/the-nala-project/nala-web:3da7973), reading the loaded prod data (2,362 hulls, 225 designs). Weekly pg_dump job and the /healthz availability check are on. Stripe keys not set yet (buy buttons inactive). Locks still off.
Region Central US, resource group `rg-nala-prod`. Everything here is Terraform; state is in the same state
account as dev, blob `nala-prod.tfstate`. `terraform.tfvars`, `backend.hcl` and `tfplan` are git-ignored.

## The picture

```
Internet ──HTTPS──▶ yachtpedigree.com ─▶ Web app (Container Apps, snet-apps) ──5432──▶ PostgreSQL (snet-db, no public address)
                                                     │                                        ▲
                                                     └──443──▶ Blob storage (firewall + service endpoint)
BJ's Mac ──SSH, BJ's IP only──▶ Jump host (snet-admin) ──5432───────────────────────────────────┘
BJ's Mac ──HTTPS, BJ's IP only──▶ Blob storage (to upload bronze_local) and Key Vault
```

## Each part, in plain English

| Part | Name | What it is and why | ~$/month |
|---|---|---|---|
| Resource group | rg-nala-prod | A folder for everything prod, so prod and dev never mix | 0 |
| Virtual network | vnet-nala-prod 10.50.0.0/16 | Prod's own private network in Azure. Four rooms (subnets): apps, db, pe (private connections), admin | 0 |
| Firewall rules (NSGs) | nsg-* | Door rules per room. Apps: only web traffic (80/443) from the internet. DB: only port 5432 from the apps and admin rooms. Admin: SSH only from BJ's home IP | 0 |
| Private DNS | nala-prod.private.postgres.database.azure.com | Inside the network, the database name points to a private 10.50.x address | ~0.50 |
| PostgreSQL 16 | psql-nala-prod-csn8 | The prod database, smallest size (B1ms, 32 GB). Backups kept 35 days, with a copy in East US 2 (geo-redundant); Azure patches it Sundays 07:00 UTC. It lives in the db room and **has no public address**. Sign-in is Microsoft accounts only; there are no database passwords. It starts empty (decision 71) | ~16 |
| Blob storage | stnalaprodcsn8 (bronze, exports, pgdump) | Files: raw sources (bronze), exports, weekly database dumps. 3 copies here + 3 in East US 2 (GRS). Account keys off. The firewall refuses everyone except the web app, backup job and jump host (over service endpoints, Azure's backbone) and BJ's IP (uploads). Bronze goes to the cheaper "cool" tier after 30 days; dumps are deleted after 12 weeks | ~0.10 + data |
| Key Vault | kv-nala-prod-csn8 | The safe for secrets (Stripe keys later). Only the web app and BJ's IP can reach it. Deleted secrets can be recovered for 90 days. Secret values are never in the repo or in Terraform state | pennies |
| App identity | id-web-nala-prod | A Microsoft "account" for the web app itself: it pulls the app image, reads Key Vault, reads/writes blob and (later) signs in to PostgreSQL. No passwords anywhere | 0 |
| Images | ghcr.io/the-nala-project/nala-web, nala-pgdump | The packaged programs, public on GitHub's free registry, built by the `images` workflow. They hold no secrets | 0 |
| Weekly dump job | job-pgdump-nala-prod | Sundays 09:00 UTC: `pg_dump` of the database into pgdump/, signed in as its own read-only identity. A second, portable backup | ~0 |
| Availability check | healthz-nala-prod | Every 15 min from Chicago and San Antonio; emails BJ if both fail or the certificate is about to expire | ~3-7 (estimate) |
| Container Apps environment + app | cae-nala-prod / ca-web-nala-prod | Runs the web program. Public HTTPS only (HTTP redirects). Scales to zero: nothing runs, and nothing is billed, while nobody visits; the first visit after a quiet spell waits a few seconds | ~0 at low traffic |
| Custom domain + certificates | yachtpedigree.com, www | Free certificates that Azure manages and renews. Step 2 (below) | 0 |
| Logs | log-nala-prod | Database, Key Vault and storage logs, capped at 0.1 GB a day | 0 (free allowance) |
| Jump host | vm-jump-nala-prod | A tiny Linux machine in the admin room: BJ's way in to the private database (SSH tunnel). Key only, BJ's IP only, switches off at 7 pm Eastern. Its public IP exists only between `jump.sh up` and `jump.sh down` | cents per hour used |
| Budget | budget-nala-prod | Emails at 80% actual / 100% forecast of $50 | 0 |
| Locks | (off until verified) | `locks_enabled = true` stops the database and Key Vault being deleted by mistake | 0 |

**Total: about $20-25/month** near idle (database ~$16 + geo backups + availability check), plus cents per hour the jump host is up. Dev's free database hours are already used, so prod's database is billed.

## How to run it

```bash
cd ~/nala-project/infra/envs/prod
terraform init -backend-config=backend.hcl
terraform plan -out=tfplan      # review
terraform apply tfplan          # only with BJ's OK
```

1. **Step 1 (apply):** builds everything, with a placeholder web page. `terraform output dns_records` prints 4 records.
2. **DNS (BJ, at Cloudflare):** add those records, **DNS only (grey cloud)**, not proxied.
3. **Step 2:** set `custom_domains_enabled = true` in terraform.tfvars, then plan and apply. Terraform adds both hostnames, Azure issues the certificates (~5 min), and `terraform_data.bind_cert` attaches them (if one bind fails because both ran at once, apply again).
4. **Migrations (BJ's OK):** `infra/envs/prod/with_prod_db.sh sqlx migrate run --source db/migrations` from ~/nala-project. Always the live `db/migrations` folder, never a copy.
4a. **Jump host:** `infra/envs/prod/jump.sh up` before database work, `jump.sh down` after.
5. **Bronze upload (BJ's OK):** `az storage blob upload-batch --auth-mode login --account-name stnalaprodcsn8 -d bronze -s bronze_local`
6. **Loads (BJ's OK):** the 12 steps in `db/REBUILD.md`, each one run through `infra/envs/prod/with_prod_db.sh` (in place of `db/with_dev_db.sh`). Compare the counts with dev after each step. Two parts aren't built yet: the curation replay, and migrations 30-32 and 36-37 being re-run once data is loaded.
7. **The real app:** run the `images` workflow on GitHub (Actions tab), make both packages public once (GitHub package settings), then set `web_image`, `web_port = 8080`, `web_health_path = "/healthz"` and `backup_image`, and apply. The app's PostgreSQL role is created once, through the tunnel, with `pgaadauth_create_principal('id-web-nala-prod', false, false)` plus read-only grants (BJ's OK).
7a. **Stripe:** BJ stores the keys with `az keyvault secret set --vault-name kv-nala-prod-csn8 -n stripe-secret-key` (and `-n stripe-webhook-secret`). Then set `stripe_secrets_enabled = true` and apply.

## What the web app is given (env vars)
| Variable | Value | Why |
|---|---|---|
| PORT | `web_port` | Listen on 0.0.0.0:$PORT |
| NALA_PUBLIC | 1 | Public read-only mode, with the curator pages off |
| NALA_PUBLIC_URL | https://yachtpedigree.com | Stripe return links |
| AZURE_CLIENT_ID | the app identity's client id | Which identity to take a database token for (in place of the `az` CLI) |
| PGHOST / PGDATABASE / PGUSER | private server name / nala / id-web-nala-prod | Database sign-in with that token |
| STRIPE_SECRET_KEY, STRIPE_WEBHOOK_SECRET | from Key Vault (when `stripe_secrets_enabled`) | Never in the repo or Terraform state |
8. After everything is verified: `locks_enabled = true`, and `storage_admin_ip_access = false` if no more uploads come from the Mac.

The jump host's SSH key is `~/.ssh/nala_prod_jump` on BJ's Mac (no passphrase; add one with `ssh-keygen -p -f ~/.ssh/nala_prod_jump`).
