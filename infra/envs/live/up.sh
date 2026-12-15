#!/bin/bash
# Build or update the WHOLE Nala live environment, non-interactively:
#   Azure resources -> bronze files to Blob -> PostgreSQL ready -> schema + full data load from bronze (if the database
#   is empty) -> app login -> Stripe test price -> app restart -> health check -> backup.
# Safe to rerun: it only (re)loads data when the database is empty, unless REBUILD_DATA=1.
#   infra/envs/live/up.sh                    first build, or bring everything up to date
#   REBUILD_DATA=1 infra/envs/live/up.sh     drop the database and reload it all from bronze
# Needs once: `az login`. Log: ~/nala-backups/up_<time>.log
set -euo pipefail
. "$(dirname "$0")/lib.sh"
mutate_guard "$@"   # SOP: backup after
TS=$(date +%Y-%m-%d_%H%M); LOG="$BK/up_$TS.log"
exec > >(tee -a "$LOG") 2>&1
cd "$ROOT"

say "0 preflight"
for t in az terraform psql pg_dump pg_restore cargo sqlx python3 curl openssl; do command -v $t >/dev/null || die "'$t' is not installed"; done
az account show -o none 2>/dev/null || die "not signed in to Azure: run 'az login' once, then rerun up.sh"
[ -f bronze_local/uscg/vesdocNov26Rtab.txt ] && [ -f data/curation/replay.json ] || die "bronze_local/ or data/curation/replay.json is missing"

say "1 secrets (.env.live) and Stripe test keys"
STRIPE_KEY=""; [ -f .env.stripe ] && STRIPE_KEY=$(grep '^STRIPE_SECRET_KEY=' .env.stripe | cut -d= -f2- | tr -d "\"' ")
case "$STRIPE_KEY" in sk_test_*|rk_test_*) ;; *) STRIPE_KEY="";; esac
if [ -n "$STRIPE_KEY" ] && [ -z "${STRIPE_WEBHOOK_SECRET:-}" ] && command -v stripe >/dev/null; then
  W=$(stripe webhook_endpoints create --api-key "$STRIPE_KEY" --url "https://yachtpedigree.com/stripe/webhook" \
        -d "enabled_events[]=checkout.session.completed" 2>/dev/null | python3 -c 'import json,sys; print(json.load(sys.stdin).get("secret",""))' || true)
  [ -n "$W" ] && { echo "STRIPE_WEBHOOK_SECRET=$W" >> "$ENVF"; STRIPE_WEBHOOK_SECRET=$W; echo "Stripe webhook endpoint created"; }
fi
STRIPE_LIVE=false; DOSSIER_PRICE=price_1UgFbwEVQMCnjUgC7DMFpBW1   # test (sandbox) price
case "${STRIPE_LIVE_SECRET_KEY:-}" in sk_live_*|rk_live_*)   # stripe_go_live.sh wrote live values into .env.live: they win
  STRIPE_KEY=$STRIPE_LIVE_SECRET_KEY; STRIPE_WEBHOOK_SECRET=$STRIPE_LIVE_WEBHOOK_SECRET; DOSSIER_PRICE=$STRIPE_LIVE_PRICE_DOSSIER_1; STRIPE_LIVE=true;; esac
echo "Stripe: $([ "$STRIPE_LIVE" = true ] && echo "LIVE key (real payments)" || { [ -n "$STRIPE_KEY" ] && echo "test key found" || echo "no test key: payments stay off"; })"

say "2 Azure resources (terraform)"
cd "$HERE"
export TF_IN_AUTOMATION=1 TF_INPUT=0
export TF_VAR_suffix="$SUFFIX" TF_VAR_db_admin_password="$DB_ADMIN_PASSWORD" TF_VAR_db_app_password="$DB_APP_PASSWORD" TF_VAR_db_loader_password="$LOADER_PASSWORD"
export TF_VAR_stripe_secret_key="$STRIPE_KEY" TF_VAR_stripe_webhook_secret="${STRIPE_WEBHOOK_SECRET:-}" TF_VAR_stripe_live="$STRIPE_LIVE"
# sign-in email (optional): NALA_EMAIL_PROVIDER / NALA_EMAIL_KEY / NALA_EMAIL_FROM in .env.live
export TF_VAR_email_provider="${NALA_EMAIL_PROVIDER:-}" TF_VAR_email_key="${NALA_EMAIL_KEY:-}" TF_VAR_email_from="${NALA_EMAIL_FROM:-}"
domains_ready() {   # Cloudflare already points yachtpedigree.com and www at this environment?
  local ip fq vid; ip=$(out env_static_ip); fq=$(out web_fqdn); vid=$(out domain_verification_id)
  [ -n "$ip" ] && command -v dig >/dev/null || { echo false; return; }
  if [ "$(dig +short A yachtpedigree.com | tail -1)" = "$ip" ] && dig +short TXT asuid.yachtpedigree.com | grep -q "$vid" \
     && dig +short CNAME www.yachtpedigree.com | grep -q "$fq" && dig +short TXT asuid.www.yachtpedigree.com | grep -q "$vid"; then echo true; else echo false; fi; }
terraform init -input=false >/dev/null
D=$(domains_ready)
terraform plan -out=up.tfplan -input=false -var "custom_domains_enabled=$D" >/dev/null
DESTROY=$(terraform show -json up.tfplan | python3 -c 'import json,sys; p=json.load(sys.stdin); print(sum(1 for r in p.get("resource_changes",[]) if "delete" in r["change"]["actions"]))')
if [ "$DESTROY" != 0 ] && [ "${ALLOW_DESTROY:-0}" != 1 ]; then
  terraform show -no-color up.tfplan | grep -E "will be destroyed|must be replaced" || true
  die "this plan would destroy or replace $DESTROY resource(s). Nothing was changed. (ALLOW_DESTROY=1 only if you mean it)"; fi
terraform apply -auto-approve -input=false up.tfplan
if [ "$D" = false ] && [ "$(domains_ready)" = true ]; then
  terraform apply -auto-approve -input=false -var "custom_domains_enabled=true"; D=true; fi
cp terraform.tfstate "$BK/live.tfstate.$TS"; cp "$ENVF" "$BK/env.live.$TS"
RG=$(out resource_group); APP=$(out web_app); SA=$(out storage_account); DBS=$(out db_server); URL=$(out web_url)
cd "$ROOT"

say "3 bronze files -> Blob (only if the container is empty)"
KEY=$(az storage account keys list -n "$SA" -g "$RG" --query "[0].value" -o tsv)
N=$(az storage blob list --account-name "$SA" --account-key "$KEY" -c bronze --num-results 1 --query "length(@)" -o tsv 2>/dev/null || echo 0)
if [ "${N:-0}" = 0 ]; then
  az storage blob upload-batch --account-name "$SA" --account-key "$KEY" -d bronze -s bronze_local --max-connections 8 --only-show-errors -o none
  echo "uploaded bronze_local/ to $SA/bronze"
else echo "bronze container already has files: left as is"; fi

say "4 PostgreSQL reachable"
allow_my_ip
for i in $(seq 1 30); do psql "$(admin_url postgres)" -X -qAt -c "SELECT 1" >/dev/null 2>&1 && break; [ $i = 30 ] && die "database not reachable after 15 minutes"; sleep 30; done
PRE=$(psql "$(admin_url postgres)" -X -qAt -c "SHOW shared_preload_libraries") || die "the server settings could not be read: the server was not restarted"
if ! grep -q age <<< "$PRE"; then
  echo "restarting the server so the extension settings take effect"; az postgres flexible-server restart -g "$RG" -n "$DBS" -o none
  for i in $(seq 1 30); do psql "$(admin_url postgres)" -X -qAt -c "SELECT 1" >/dev/null 2>&1 && break; sleep 20; done
fi
echo "database ready: $(out db_host)"

say "5 data"
HAVE=$(psql "$(admin_url nala)" -X -qAt -c "SELECT CASE WHEN to_regclass('core.entity') IS NULL THEN 0 ELSE (SELECT count(*) FROM core.entity) END") \
  || die "the live database could not be read: nothing was loaded (a failed read is not an empty database)"
[[ "$HAVE" =~ ^[0-9]+$ ]] || die "the live database gave no count: nothing was loaded"
if [ "${REBUILD_DATA:-0}" = 1 ] && [ "$HAVE" != 0 ]; then
  echo "REBUILD_DATA=1: dropping and recreating the nala database"; pg_dump "$(admin_url nala)" -Fc --no-owner -f "$BK/nala_before_rebuild_$TS.dump" || true
  psql "$(admin_url postgres)" -X -v ON_ERROR_STOP=1 -c "DROP DATABASE nala WITH (FORCE)" -c "CREATE DATABASE nala"; HAVE=0
fi
if [ "$HAVE" = 0 ]; then
  # BJ: never load or replay everything without his exact permission; an empty live database is an accident until he says not
  [ "${FULL_LOAD:-0}" = 1 ] || die "the database is empty: a full load needs FULL_LOAD=1, and BJ's permission"
  echo "empty database: full load from bronze (schema, rules, brokers, USCG, Canada, catalog, images, gear, curation replay)"
  DATABASE_URL=$(admin_url nala) LOG=/dev/null db/rebuild_prod_steps.sh
else echo "database already has $HAVE entities: data left as is (REBUILD_DATA=1 to reload)"
  DATABASE_URL=$(admin_url nala) sqlx migrate run --source db/migrations; fi

say "6 app login + grants"
psql "$(admin_url nala)" -X -q -v ON_ERROR_STOP=1 -v pw="$DB_APP_PASSWORD" -f "$HERE/app_grants.sql"
psql "$(admin_url nala)" -X -q -v ON_ERROR_STOP=1 -v pw="$LOADER_PASSWORD" -f "$HERE/loader_grants.sql"   # scheduled scraper's login
if [ -n "$STRIPE_KEY" ]; then
  psql "$(admin_url nala)" -X -qAt -c "UPDATE member.product SET stripe_price_id='$DOSSIER_PRICE' WHERE product='dossier_1' RETURNING 'Stripe price set on '||product"; fi

say "7 app restart + health"
# NO_RESTART=1 (release.sh): the new web image is deployed right after this, and that is the one restart
if [ "${NO_RESTART:-0}" = 1 ]; then echo "restart left to the deploy"; else
REV=$(az containerapp show -n "$APP" -g "$RG" --query properties.latestRevisionName -o tsv)
az containerapp revision restart -n "$APP" -g "$RG" --revision "$REV" -o none; fi
for i in $(seq 1 20); do C=$(curl -s -o /dev/null -w '%{http_code}' --max-time 30 "$URL/" || true); [ "$C" = 200 ] && break; sleep 15; done
echo "home page: $C   healthz: $(curl -s -o /dev/null -w '%{http_code}' --max-time 20 "$URL/healthz")"

say "8 backup"
if [ "${NO_RESTART:-0}" = 1 ]; then echo "left to the complete backup at the end of the release"; else "$HERE/backup.sh"; fi

say "DONE"
psql "$(admin_url nala)" -X -c "SELECT (SELECT count(*) FROM core.entity WHERE entity_type='hull' AND merged_into IS NULL) AS hulls, (SELECT count(*) FROM core.entity WHERE entity_type='design' AND merged_into IS NULL) AS designs, (SELECT count(*) FROM _sqlx_migrations) AS migrations"
echo "Site (Azure address): $URL"
if [ "$D" = true ]; then echo "Site: https://yachtpedigree.com"
else cat <<EOF
yachtpedigree.com is not pointed here yet. In Cloudflare (DNS only, grey cloud), set:
  A      yachtpedigree.com          $(cd "$HERE" && terraform output -raw env_static_ip)
  CNAME  www                        $(cd "$HERE" && terraform output -raw web_fqdn)
  TXT    asuid                      $(cd "$HERE" && terraform output -raw domain_verification_id)
  TXT    asuid.www                  $(cd "$HERE" && terraform output -raw domain_verification_id)
then run up.sh again: it sees the records and binds the domain with free certificates.
EOF
fi
echo "Log: $LOG"
