#!/bin/bash
# The curators web app (BJ Dec 2): a security group with BJ in it, Microsoft sign-in, its own app and database login.
#   bash infra/envs/live/curators.sh             set up, or update to the image the public site runs (rerunnable)
#   bash infra/envs/live/curators.sh add <email or object id> <short name>    add a curator already in the directory
# Order matters: sign-in is switched on BEFORE the app gets an address; then a forged sign-in header must be refused, or the
# address is taken away again. Scales to zero when nobody is using it.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
mutate_guard "$@"   # SOP: backup before and after
cd "$ROOT"
GROUP="Nala Curators"; APP=ca-curators-nala-live; NAMES="$HOME/.nala_curators"
RG=$(out resource_group); [ -n "$RG" ] || die "no terraform outputs"
TENANT=$(az account show --query tenantId -o tsv)
GID=$(az ad group list --filter "displayName eq '$GROUP'" --query '[0].id' -o tsv)
[ -n "$GID" ] || { say "security group: $GROUP"; GID=$(az ad group create --display-name "$GROUP" --mail-nickname nala-curators --query id -o tsv); }
join() { az ad group member check --group "$GID" --member-id "$1" --query value -o tsv | grep -qi true || az ad group member add --group "$GID" --member-id "$1"
         touch "$NAMES"; grep -v "^$1=" "$NAMES" > "$NAMES.t" || true; echo "$1=$2" >> "$NAMES.t"; mv "$NAMES.t" "$NAMES"; }
if [ "${1:-}" = add ]; then
  [ $# -eq 3 ] || die "usage: curators.sh add <email or object id> <short name>"
  [[ "$3" =~ ^[a-z][a-z0-9-]*$ ]] && [ "$3" != bj ] || die "short name: lower-case letters and digits, not bj"
  join "$(az ad user show --id "$2" --query id -o tsv)" "$3"
else join "$(az ad signed-in-user show --query id -o tsv)" bj; fi
NAMEV=$(paste -sd';' "$NAMES")

if [ "${1:-}" = add ]; then az containerapp update -n "$APP" -g "$RG" --set-env-vars "NALA_CURATOR_NAMES=$NAMEV" -o none; say "added $3"; exit 0; fi

say "database login"
grep -q '^CURATOR_DB_PASSWORD=' "$ENVF" || ( umask 077; echo "CURATOR_DB_PASSWORD=$(openssl rand -base64 36 | tr -dc 'A-Za-z0-9' | head -c 40)" >> "$ENVF" )
set -a; . "$ENVF"; set +a
psql "$(admin_url nala)" -X -q -v ON_ERROR_STOP=1 -v pw="$CURATOR_DB_PASSWORD" -f "$HERE/curator_grants.sql" >/dev/null
DBURL="postgres://nala_curator:${CURATOR_DB_PASSWORD}@$(out db_host):5432/nala?sslmode=require"

say "container app"
ENVN=$(az containerapp show -n "$(out web_app)" -g "$RG" --query 'properties.environmentId' -o tsv)
DOM=$(az containerapp env show --ids "$ENVN" --query properties.defaultDomain -o tsv)
URL="https://$APP.$DOM"; IMG=$(az containerapp show -n "$(out web_app)" -g "$RG" --query 'properties.template.containers[0].image' -o tsv)
NEW=0
if ! az containerapp show -n "$APP" -g "$RG" -o none 2>/dev/null; then NEW=1
  az containerapp create -n "$APP" -g "$RG" --environment "$ENVN" --image "$IMG" --cpu 0.25 --memory 0.5Gi --min-replicas 0 --max-replicas 1 \
    --secrets "database-url=$DBURL" --command console --args=--curators \
    --env-vars DATABASE_URL=secretref:database-url NALA_PUBLIC=0 NALA_CURATORS=1 PORT=8080 NALA_TOKEN_RENEW_SECS=315360000 \
      "NALA_PUBLIC_URL=$URL" "NALA_CURATOR_GROUP=$GID" "NALA_CURATOR_NAMES=$NAMEV" -o none
else
  az containerapp secret set -n "$APP" -g "$RG" --secrets "database-url=$DBURL" -o none 2>/dev/null
  az containerapp update -n "$APP" -g "$RG" --image "$IMG" --set-env-vars "NALA_PUBLIC_URL=$URL" "NALA_CURATOR_GROUP=$GID" "NALA_CURATOR_NAMES=$NAMEV" -o none
fi

say "Microsoft sign-in"
AID=$(az ad app list --filter "displayName eq 'Nala curators sign-in'" --query '[0].appId' -o tsv)
[ -n "$AID" ] || AID=$(az ad app create --display-name "Nala curators sign-in" --sign-in-audience AzureADMyOrg --enable-id-token-issuance true --query appId -o tsv)
az ad app update --id "$AID" --web-redirect-uris "$URL/.auth/login/aad/callback" --set groupMembershipClaims=SecurityGroup
az ad sp show --id "$AID" -o none 2>/dev/null || az ad sp create --id "$AID" -o none
if ! az containerapp secret list -n "$APP" -g "$RG" --query '[].name' -o tsv | grep -qx signin-secret; then
  az containerapp secret set -n "$APP" -g "$RG" --secrets "signin-secret=$(az ad app credential reset --id "$AID" --append --display-name containerapp --years 2 --query password -o tsv 2>/dev/null)" -o none
fi
az containerapp auth microsoft update -n "$APP" -g "$RG" --client-id "$AID" --client-secret-name signin-secret \
  --issuer "https://login.microsoftonline.com/$TENANT/v2.0" --yes -o none
az containerapp auth update -n "$APP" -g "$RG" --enabled true --unauthenticated-client-action RedirectToLoginPage --redirect-provider azureactivedirectory --require-https true -o none
[ "$(az containerapp auth show -n "$APP" -g "$RG" --query platform.enabled -o tsv)" = true ] || die "sign-in is not on: the app was NOT given an address"

say "address"
az containerapp ingress enable -n "$APP" -g "$RG" --type external --target-port 8080 --transport auto -o none
FORGED=$(printf '{"auth_typ":"aad","claims":[{"typ":"groups","val":"%s"},{"typ":"oid","val":"%s"}]}' "$GID" "$(head -1 "$NAMES" | cut -d= -f1)" | base64 | tr -d '\n')
OK=0; for i in $(seq 1 16); do
  C=$(curl -s -o /dev/null -w '%{http_code}' --max-time 30 -H "X-MS-CLIENT-PRINCIPAL: $FORGED" -H 'X-MS-CLIENT-PRINCIPAL-IDP: aad' "$URL/nav" || true)
  echo "forged sign-in answer: $C"
  case "$C" in 200) break;; 302|401|403) OK=1; break;; esac; sleep 15
done
if [ $OK != 1 ]; then az containerapp ingress disable -n "$APP" -g "$RG" -o none; die "a forged sign-in was not clearly refused ($C): address taken away again"; fi
say "READY: $URL   (group: $GROUP; members: $(cut -d= -f2 "$NAMES" | paste -sd, -))"
echo "The Curators link: put curators_url = \"$URL\" in terraform.tfvars; it appears with the next release (up.sh)."
