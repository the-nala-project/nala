# Nala prod: disaster recovery runbook

`full_backup.sh` writes a snapshot to `~/nala-backups/<date>/`; this file is copied into it. Pick the case that fits,
then follow the steps. Everything is run from BJ's Mac, from the repo root unless said otherwise.

| Case | What's lost | Do |
|---|---|---|
| A. Bad deploy | the new version | Portal or `az containerapp revision activate` the previous revision, or set `web_image` back and apply |
| B. Bad data / mistake | rows in the database | **Point-in-time restore** (last 35 days) to a new server, check it, switch over. Steps 7a |
| C. Database server gone | the server | Terraform recreates it; restore the dump (7b) or rebuild from sources (7c) |
| D. Resource group / subscription gone | everything in Azure | All steps 0–11 |
| E. This Mac gone | local config, tools | Steps 0–2 on a new Mac from a copy of the snapshot, then carry on with what's needed |

## What the snapshot holds
| Folder | Contents | Restores |
|---|---|---|
| `git/` | `nala.bundle` (every branch, tag, commit), GitHub repo + workflow + GHCR image lists | all code, Terraform, SQL, migrations, workflows |
| `terraform/` | prod state, outputs, **tfvars, backend.hcl, lock file** (git-ignored), jump host public key | the whole environment's definition and its current state |
| `azure/` | **ARM template export** of rg-nala-prod and rg-nala-tfstate; JSON of every resource, container app + revisions, PostgreSQL server + parameters + Entra admins, Key Vault, storage, network, identities, role assignments, locks | an independent record of what was actually deployed; fallback if Terraform state is unusable |
| `keyvault/` | Key Vault's own encrypted secret backups (`.kvbackup`) | Stripe keys; restorable only into the same subscription and geography |
| `local_config/` | `.env.stripe`, `nala.env`, backend files (**secrets**) | local tooling |
| `stripe/` | products, prices, webhook endpoints (secrets removed) | Stripe sandbox set-up |
| `database/` | `nala.dump` (pg_dump, custom format), Entra logins, security labels, migrations applied, row counts, extensions | all data, including member and purchase records (the only data that can't be rebuilt) |
| `sources/` | `data/`, `bronze_local/` | a full data rebuild from saved source files (decision 71, db/REBUILD.md) |

**Not in the snapshot (take these separately, once):** Cloudflare DNS (Cloudflare dashboard → yachtpedigree.com → DNS →
Export, keep the zone file with the snapshot), the jump host **private** key `~/.ssh/nala_prod_jump` (or make a new key
pair: step 6), the Stripe account itself, GitHub organisation settings, Entra tenant users.

## 0. Tools (new Mac)
`brew install azure-cli terraform gh libpq stripe/stripe-cli/stripe` (put libpq's `bin` on PATH: psql/pg_dump 16+), Rust
via rustup, `cargo install sqlx-cli --no-default-features --features postgres,rustls`. Then `az login`, `gh auth login`.

## 1. Code
```sh
git clone ~/nala-backups/<date>/git/nala.bundle ~/nala-project && cd ~/nala-project
git checkout cleanup/rel-1.0          # the branch prod was built from (git/state.txt shows HEAD)
git remote set-url origin https://github.com/the-nala-project/nala.git   # if GitHub still exists
```
GitHub gone: create the repo again, `git push --all && git push --tags`, re-enable Actions (no stored secrets needed).

## 2. Local config
```sh
S=~/nala-backups/<date>
tar xzf $S/local_config/local_config_SECRETS.tgz -C ~/nala-project
cp $S/terraform/{terraform.tfvars,backend.hcl,.terraform.lock.hcl} infra/envs/prod/
```

## 3. Terraform state
- **State storage still there** (rg-nala-tfstate): `cd infra/envs/prod && terraform init -backend-config=backend.hcl`.
- **State storage gone:** recreate the storage account + `tfstate` container (see `azure/arm_rg-nala-tfstate.json`), init,
  then `terraform state push $S/terraform/nala-prod.tfstate.json` ONLY if the Azure resources still exist.
- **Rebuilding into an empty subscription/resource group:** do NOT push the old state. Start empty. Set a new
  `name_suffix` in tfvars if the old Key Vault / storage names are still held (Key Vault names stay reserved during its
  90-day soft delete; `az keyvault recover -n kv-nala-prod-csn8` brings the old one back instead). Update
  `subscription_id`, `entra_admin_*`, `admin_ip_addresses` if they changed.

## 4. Build the environment
First pass with the dependent features off (each needs something that doesn't exist yet):
```sh
terraform apply -var stripe_secrets_enabled=false -var custom_domains_enabled=false -var locks_enabled=false
```
Images: `web_image` / `backup_image` in tfvars point at GHCR. If those packages are gone, run the GitHub **images**
workflow on the bundle's commit and use the new sha.

## 5. Secrets
Same subscription and geography: `for f in $S/keyvault/*.kvbackup; do az keyvault secret restore --vault-name <kv> --file "$f"; done`.
Otherwise: `infra/envs/prod/stripe_test_setup.sh` (creates a new webhook and stores both secrets).

## 6. Jump host
New key pair if the private key is lost: `ssh-keygen -t ed25519 -f ~/.ssh/nala_prod_jump`, then `infra/envs/prod/jump.sh up`.

## 7. Data
**7a. Point-in-time restore (server exists, last 35 days):** Portal → the PostgreSQL server → Overview → Restore →
point in time → a NEW server name. Check it through the tunnel, then point Terraform/the app at it (or rename).
Vaulted backups (Backup vault, weekly) restore **to files** in a storage container; load those with `pg_restore`.
**7b. From the snapshot's dump:**
```sh
infra/envs/prod/with_prod_db.sh bash -c 'pg_restore --no-owner --no-privileges --exit-on-error -d "$DATABASE_URL" ~/nala-backups/<date>/database/nala.dump'
```
**7c. Rebuild from sources** (no dump available): `db/REBUILD.md`, with `sources/` unpacked into the repo.

**After any of 7a–7c, always:** `infra/envs/prod/db_logins.sh` (creates or repairs the app and backup logins and their
Entra labels, reapplies grants). Skipping this is exactly what caused the 2026-11-29 outage. Then compare
`database/row_counts.txt` and `database/migrations.txt`.

## 8. Stripe on
Set `stripe_secrets_enabled = true`, apply. Set the price ids from `stripe/prices.json` on `member.product` (only
`dossier_1` while sign-in doesn't exist: PLATFORM_REVIEW gap 4).

## 9. Domain
Cloudflare: the 4 records from `terraform output dns_records` (A @, CNAME www, TXT asuid, TXT asuid.www; grey cloud).
Then `custom_domains_enabled = true`, apply.

## 10. Locks and backups
`locks_enabled = true`, apply. Backup vault: re-protect the server (portal: Backup vault → + Backup). Confirm the weekly
pg_dump job runs: `az containerapp job start -n job-pgdump-nala-prod -g rg-nala-prod`.

## 11. Check
`curl https://yachtpedigree.com/healthz` → ok; landing page lists the classes; `/pricing`; a test purchase (4242 4242 4242 4242).
`terraform plan` → no changes. Take a fresh `full_backup.sh`.
