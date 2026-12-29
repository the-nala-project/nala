#!/bin/bash
# Full disaster-recovery snapshot of Nala prod: everything needed to rebuild the whole environment from nothing.
# Writes ~/nala-backups/<UTC date-time>/ (private: folder 700, secret files 600). Run from anywhere on BJ's Mac.
#   infra/envs/prod/full_backup.sh            everything (jump host must be up for the database part)
#   NALA_SKIP_DB=1 infra/envs/prod/full_backup.sh    everything except the database dump
#   NALA_SKIP_BRONZE=1 ...                            skip the ~1 GB bronze_local source files
# Each step is recorded OK / FAIL in MANIFEST.txt; one failing step does not stop the others. Restore: DR.md (same folder).
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"; TF="$ROOT/infra/envs/prod"; RG=rg-nala-prod
KV=$(cd "$TF" && terraform output -raw key_vault); PG=$(cd "$TF" && terraform output -raw postgres_host | cut -d. -f1); APP=ca-web-nala-prod; JOB=job-pgdump-nala-prod
OUT="$HOME/nala-backups/$(date -u +%Y-%m-%d_%H%MZ)"; umask 077; mkdir -p "$OUT"/{git,terraform,azure,keyvault,database,stripe,local_config,sources}
M="$OUT/MANIFEST.txt"; echo "Nala prod DR snapshot $(date -u) from $(hostname)" > "$M"
step() { local name="$1"; shift; printf '%-45s ' "$name"; if ( "$@" ) >>"$OUT/backup.log" 2>&1; then echo OK; echo "OK    $name" >>"$M"; else echo FAIL; echo "FAIL  $name (see backup.log)" >>"$M"; fi; }
echo "Writing to $OUT"

# ---- 1. Code and history (GitHub has it too; this copy needs no GitHub) ----
g_bundle() { cd "$ROOT" && git bundle create "$OUT/git/nala.bundle" --all && git bundle verify "$OUT/git/nala.bundle"; }
g_state()  { cd "$ROOT" && { git rev-parse HEAD; git branch -a -v; git status --short; git stash list; } > "$OUT/git/state.txt"; }
g_hub()    { gh repo view the-nala-project/nala --json name,visibility,defaultBranchRef,url > "$OUT/git/github_repo.json" &&
             gh api repos/the-nala-project/nala/actions/workflows > "$OUT/git/github_workflows.json" &&
             { gh api "orgs/the-nala-project/packages/container/nala-web/versions?per_page=30" ||
               gh api "user/packages/container/nala-web/versions?per_page=30"; } > "$OUT/git/ghcr_nala-web_versions.json"; }
step "git bundle (all branches, tags, history)" g_bundle
step "git state (HEAD, branches, uncommitted)"  g_state
step "GitHub repo, workflows, image versions"    g_hub

# ---- 2. Terraform: state + the git-ignored inputs that the code needs ----
t_state()  { cd "$TF" && terraform state pull > "$OUT/terraform/nala-prod.tfstate.json" && terraform output -json > "$OUT/terraform/outputs.json"; }
t_inputs() { cd "$TF" && cp terraform.tfvars backend.hcl .terraform.lock.hcl "$OUT/terraform/" && cp "$HOME/.ssh/nala_prod_jump.pub" "$OUT/terraform/" && terraform version -json > "$OUT/terraform/terraform_version.json"; }
t_dev()    { for d in "$ROOT"/infra/envs/*/; do n=$(basename "$d"); [ "$n" = prod ] && continue; mkdir -p "$OUT/terraform/$n";
             cp "$d"terraform.tfvars "$d"backend.hcl "$d".terraform.lock.hcl "$OUT/terraform/$n/" 2>/dev/null || true; done; }
step "Terraform state + outputs (prod)"          t_state
step "Terraform tfvars, backend, lock (prod)"    t_inputs
step "Terraform tfvars/backend (other envs)"     t_dev

# ---- 3. Azure: what is actually deployed (independent of Terraform) ----
a_arm()  { for g in $RG rg-nala-tfstate; do az group export -n "$g" --skip-all-params --include-comments -o json > "$OUT/azure/arm_$g.json" || return 1; done; }
a_list() { az resource list -g $RG -o json > "$OUT/azure/resources.json" && az group show -n $RG -o json > "$OUT/azure/resource_group.json"; }
a_app()  { az containerapp show -n $APP -g $RG -o json > "$OUT/azure/containerapp.json" &&
           az containerapp revision list -n $APP -g $RG --all -o json > "$OUT/azure/containerapp_revisions.json" &&
           az containerapp env list -g $RG -o json > "$OUT/azure/containerapp_env.json" &&
           az containerapp job show -n $JOB -g $RG -o json > "$OUT/azure/pgdump_job.json"; }
a_pg()   { az postgres flexible-server show -n $PG -g $RG -o json > "$OUT/azure/postgres_server.json" &&
           az postgres flexible-server parameter list -s $PG -g $RG -o json > "$OUT/azure/postgres_parameters.json" &&
           az postgres flexible-server ad-admin list -s $PG -g $RG -o json > "$OUT/azure/postgres_entra_admins.json"; }
a_misc() { az keyvault show -n $KV -o json > "$OUT/azure/keyvault.json" &&
           az storage account list -g $RG -o json > "$OUT/azure/storage_accounts.json" &&
           az network vnet list -g $RG -o json > "$OUT/azure/vnets.json" && az network nsg list -g $RG -o json > "$OUT/azure/nsgs.json" &&
           az network private-dns zone list -g $RG -o json > "$OUT/azure/private_dns.json" &&
           az identity list -g $RG -o json > "$OUT/azure/identities.json" &&
           az role assignment list -g $RG --all -o json > "$OUT/azure/role_assignments.json" &&
           az lock list -g $RG -o json > "$OUT/azure/locks.json" && az account show -o json > "$OUT/azure/subscription.json"; }
step "ARM template export (rg-nala-prod, tfstate)" a_arm
step "Resource inventory"                        a_list
step "Container app, revisions, env, dump job"   a_app
step "PostgreSQL server, parameters, admins"     a_pg
step "Key Vault, storage, network, identities, roles, locks" a_misc

# ---- 4. Secrets: Key Vault's own encrypted backups (restorable only into this subscription and geography) ----
k_backup() { for n in $(az keyvault secret list --vault-name $KV --query "[].name" -o tsv); do
               az keyvault secret backup --vault-name $KV --name "$n" --file "$OUT/keyvault/$n.kvbackup" -o none || return 1; done;
             az keyvault secret list --vault-name $KV --query "[].{name:name,enabled:attributes.enabled,updated:attributes.updated}" -o table > "$OUT/keyvault/index.txt"; }
step "Key Vault secrets (encrypted backups)"     k_backup

# ---- 5. Local config that is not in git (holds secrets: kept 600 in this private folder) ----
l_cfg() { cd "$ROOT" && tar czf "$OUT/local_config/local_config_SECRETS.tgz" $(ls -d .env* nala.env infra/envs/*/backend.hcl 2>/dev/null) &&
          tar tzf "$OUT/local_config/local_config_SECRETS.tgz" > "$OUT/local_config/index.txt"; }
step "Local .env / nala.env / backend files"     l_cfg

# ---- 6. Stripe configuration (test sandbox): products, prices, webhooks. No customer card data exists anywhere in Nala ----
s_cfg() { K=$(grep '^STRIPE_SECRET_KEY=' "$ROOT/.env.stripe" | cut -d= -f2- | tr -d "\"' ");
          for o in products prices webhook_endpoints; do stripe $o list --limit 100 --api-key "$K" > "$OUT/stripe/$o.json" || return 1; done;
          grep -h '"secret"' "$OUT/stripe/webhook_endpoints.json" >/dev/null && sed -i '' 's/"secret": "[^"]*"/"secret": "(removed)"/' "$OUT/stripe/webhook_endpoints.json"; true; }
step "Stripe products, prices, webhooks"         s_cfg

# ---- 7. Database: full dump + the logins/labels that a restore must recreate ----
d_dump() { "$TF/with_prod_db.sh" bash -c '
  set -euo pipefail; O="$1"; P="$(printf %s "$DATABASE_URL" | sed "s#/nala?#/postgres?#")"
  pg_dump --version > "$O/database/pg_dump_version.txt"
  pg_dump "$DATABASE_URL" -Fc -f "$O/database/nala.dump" && pg_restore -l "$O/database/nala.dump" > "$O/database/nala.dump.toc"
  pg_dumpall -d "$P" --globals-only --no-role-passwords -f "$O/database/globals.sql" || echo "pg_dumpall globals not allowed here (fine: db_logins.sh recreates logins)" >&2
  psql "$P" -X -c "SELECT rolname, principaltype, objectid FROM pgaadauth_list_principals(false) ORDER BY 1" > "$O/database/entra_logins.txt"
  psql "$P" -X -c "SELECT objname, provider, label FROM pg_seclabels ORDER BY 1" > "$O/database/security_labels.txt"
  psql "$DATABASE_URL" -X -c "SELECT version, description, success FROM _sqlx_migrations ORDER BY version" > "$O/database/migrations.txt"
  psql "$DATABASE_URL" -X -c "SELECT schemaname, relname, n_live_tup FROM pg_stat_user_tables ORDER BY 1,2" > "$O/database/row_counts.txt"
  psql "$DATABASE_URL" -X -c "SELECT extname, extversion FROM pg_extension ORDER BY 1" > "$O/database/extensions.txt"' _ "$OUT"; }
if [ "${NALA_SKIP_DB:-}" = 1 ]; then echo "SKIP  database (NALA_SKIP_DB=1)" >>"$M"; else step "Database dump (nala) + logins, labels, counts" d_dump; fi

# ---- 8. Source data the whole data set is rebuilt from (decision 71) ----
s_data()   { cd "$ROOT" && tar czf "$OUT/sources/data.tgz" data db/curation 2>/dev/null || tar czf "$OUT/sources/data.tgz" data; }
s_bronze() { cd "$ROOT" && tar czf "$OUT/sources/bronze_local.tgz" bronze_local; }
step "data/ (curation replay etc.)"              s_data
if [ "${NALA_SKIP_BRONZE:-}" = 1 ]; then echo "SKIP  bronze_local (NALA_SKIP_BRONZE=1)" >>"$M"; else step "bronze_local source files (~1 GB)" s_bronze; fi

# ---- 9. Runbook + checksums ----
cp "$TF/DR.md" "$OUT/DR.md" 2>/dev/null; echo "OK    DR.md runbook copied" >>"$M"
( cd "$OUT" && find . -type f ! -name SHA256SUMS -print0 | xargs -0 shasum -a 256 > SHA256SUMS )
echo; cat "$M"; du -sh "$OUT"
echo "Copy this folder somewhere off this Mac too (external drive, or a private cloud folder): it holds secrets."
