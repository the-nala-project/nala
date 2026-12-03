#!/bin/bash
# FLASHBACK snapshot: everything needed to put Nala back exactly as it is now, in one folder
#   /Volumes/yachtpedigree/nala-backups (or ~/nala-backups)/flashback_<time>/   (secrets/ inside is private: mode 700, never uploaded)
# plus a copy of the non-secret parts in the storage account (blob container "backups", folder flashback_<time>/).
#   infra/envs/live/flashback.sh
# Contents: database dump (+ schema text, row counts, restore test), git tag + full repo bundle, the running app image
# (OCI layout, downloaded from GHCR) + digest, Azure exports (ARM templates + JSON of app, environment, domains,
# certificates, PostgreSQL server/firewall/parameters, storage, networks/NSGs, old prod too), Terraform state/vars,
# secrets files, DNS records, bronze source files. RESTORE.md in the folder says how to restore each part.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
TS=$(date +%Y-%m-%d_%H%M); D="$BKW/flashback_$TS"; umask 077
mkdir -p "$D"/{db,git,image,azure,secrets,dns,bronze}; chmod 700 "$D/secrets"
cd "$ROOT"
RG=$(out resource_group); APP=$(out web_app); DBS=$(out db_server); SA=$(out storage_account)
ENV=$(az containerapp show -g "$RG" -n "$APP" --query "properties.managedEnvironmentId" -o tsv | sed 's#.*/##')

say "1 database"
pg_dump "$(admin_url nala)" -Fc --no-owner -f "$D/db/nala.dump"
pg_dump "$(admin_url nala)" --schema-only --no-owner -f "$D/db/nala_schema.sql"
psql "$(admin_url nala)" -X -qAt -F'|' -c "SELECT schemaname||'.'||relname, n_live_tup FROM pg_stat_user_tables ORDER BY 1" > "$D/db/row_estimates.txt"
psql "$(admin_url nala)" -X -qAt -F'|' -c "SELECT 'hulls',count(*) FROM core.entity WHERE entity_type='hull' AND merged_into IS NULL
  UNION ALL SELECT 'designs',count(*) FROM core.entity WHERE entity_type='design' AND merged_into IS NULL
  UNION ALL SELECT 'claims',count(*) FROM core.claim UNION ALL SELECT 'relationships',count(*) FROM core.relationship
  UNION ALL SELECT 'migrations',count(*) FROM _sqlx_migrations" > "$D/db/counts.txt"
psql "$(admin_url postgres)" -X -qAt -c "SELECT rolname FROM pg_roles WHERE rolname !~ '^(pg_|azure)' ORDER BY 1" > "$D/db/roles.txt"
pg_restore -l "$D/db/nala.dump" > "$D/db/dump_contents.txt"
echo "dump: $(du -h "$D/db/nala.dump" | cut -f1), $(wc -l < "$D/db/dump_contents.txt") objects"

say "2 code"
git tag -f "flashback-$TS" >/dev/null
git bundle create "$D/git/nala.bundle" --all 2>/dev/null
git rev-parse HEAD > "$D/git/HEAD.txt"; git status --short > "$D/git/uncommitted.txt"
git diff > "$D/git/uncommitted.diff"; git ls-files --others --exclude-standard -z | xargs -0 tar -czf "$D/secrets/untracked_files.tgz" 2>/dev/null || true
echo "commit $(cat "$D/git/HEAD.txt" | cut -c1-7), tag flashback-$TS"

say "3 app image"
IMG=$(az containerapp show -g "$RG" -n "$APP" --query "properties.template.containers[0].image" -o tsv); echo "$IMG" > "$D/image/image.txt"
python3 - "$IMG" "$D/image/oci" <<'PY'
import json, os, sys, hashlib, urllib.request
img, out = sys.argv[1], sys.argv[2]
host, rest = img.split('/', 1); repo, tag = rest.rsplit(':', 1)
tok = json.load(urllib.request.urlopen(f"https://{host}/token?scope=repository:{repo}:pull"))["token"]
def get(path, accept=None):
    r = urllib.request.Request(f"https://{host}/v2/{repo}/{path}", headers={"Authorization": f"Bearer {tok}", **({"Accept": accept} if accept else {})})
    return urllib.request.urlopen(r)
os.makedirs(f"{out}/blobs/sha256", exist_ok=True)
def save(data):
    d = hashlib.sha256(data).hexdigest(); open(f"{out}/blobs/sha256/{d}", "wb").write(data); return d
ACC = ", ".join(["application/vnd.oci.image.index.v1+json", "application/vnd.docker.distribution.manifest.list.v2+json",
                 "application/vnd.oci.image.manifest.v1+json", "application/vnd.docker.distribution.manifest.v2+json"])
r = get(f"manifests/{tag}", ACC); top = r.read(); ctype = r.headers["Content-Type"]; top_d = save(top)
m = json.loads(top); man, mt = top, ctype
if "manifests" in m:   # an index: keep it whole, fetch the linux/amd64 image (and keep every manifest it lists)
    for e in m["manifests"]:
        b = get(f"manifests/{e['digest']}", e["mediaType"]).read(); save(b)
        if e.get("platform", {}).get("architecture") == "amd64" and e.get("platform", {}).get("os") == "linux": man, mt = b, e["mediaType"]
mm = json.loads(man)
for blob in [mm["config"]] + mm["layers"]:
    data = get(f"blobs/{blob['digest']}").read(); assert "sha256:" + save(data) == blob["digest"], "digest mismatch"
json.dump({"schemaVersion": 2, "manifests": [{"mediaType": ctype, "digest": "sha256:" + top_d, "size": len(top),
           "annotations": {"org.opencontainers.image.ref.name": img}}]}, open(f"{out}/index.json", "w"))
json.dump({"imageLayoutVersion": "1.0.0"}, open(f"{out}/oci-layout", "w"))
print(f"image digest sha256:{top_d}, {len(mm['layers'])} layers saved (digests verified)")
PY
( cd "$D/image" && tar -cf nala-web.oci.tar -C oci . && rm -rf oci )

say "4 Azure configuration"
for g in "$RG" rg-nala-prod; do
  az group export -g "$g" --skip-all-params -o json > "$D/azure/arm_$g.json" 2> "$D/azure/arm_$g.warnings" || echo "export of $g incomplete (see .warnings)"
  az resource list -g "$g" -o json > "$D/azure/resources_$g.json" || echo "FAILED (continuing): resource list $g"
done
az containerapp show -g "$RG" -n "$APP" -o json > "$D/azure/containerapp.json" || echo "FAILED (continuing): az containerapp show -g $RG -n $APP -o json"
az containerapp revision list -g "$RG" -n "$APP" -o json > "$D/azure/revisions.json" || echo "FAILED (continuing): az containerapp revision list -g $RG -n $APP -o json"
az containerapp hostname list -g "$RG" -n "$APP" -o json > "$D/azure/hostnames.json" || echo "FAILED (continuing): az containerapp hostname list -g $RG -n $APP -o json"
az containerapp env show -g "$RG" -n "$ENV" -o json > "$D/azure/environment.json" || echo "FAILED (continuing): az containerapp env show -g $RG -n $ENV -o json"
az containerapp env certificate list -g "$RG" -n "$ENV" -o json > "$D/azure/certificates.json" 2>/dev/null || echo "FAILED (continuing): az containerapp env certificate list -g $RG -n $ENV -o j"
az postgres flexible-server show -g "$RG" -n "$DBS" -o json > "$D/azure/postgres_server.json" || echo "FAILED (continuing): az postgres flexible-server show -g $RG -n $DBS -o json"
az postgres flexible-server firewall-rule list -g "$RG" -s "$DBS" -o json > "$D/azure/postgres_firewall.json" || echo "FAILED (continuing): az postgres flexible-server firewall-rule list -g $RG -s "
az postgres flexible-server parameter list -g "$RG" -s "$DBS" --query "[?source=='user-override']" -o json > "$D/azure/postgres_parameters.json" || echo "FAILED (continuing): az postgres flexible-server parameter list -g $RG -s $DBS"
az storage account show -g "$RG" -n "$SA" -o json > "$D/azure/storage.json" || echo "FAILED (continuing): az storage account show -g $RG -n $SA -o json"
az network nsg list -o json > "$D/azure/nsgs_all.json" || echo "FAILED (continuing): nsg list"
az network vnet list -o json > "$D/azure/vnets_all.json" || echo "FAILED (continuing): vnet list"
az network public-ip list -o json > "$D/azure/public_ips_all.json" || echo "FAILED (continuing): az network public-ip list -o json"
az postgres flexible-server list -o json > "$D/azure/postgres_servers_all.json" || echo "FAILED (continuing): az postgres flexible-server list -o json"
echo "$(ls "$D/azure" | wc -l | tr -d ' ') files"

say "5 Terraform state, variables and secrets (local only)"
for f in infra/envs/live/terraform.tfstate infra/envs/live/terraform.tfvars infra/envs/prod/terraform.tfstate infra/envs/prod/terraform.tfvars \
         infra/envs/dev/terraform.tfstate infra/envs/dev/terraform.tfvars .env.live .env.stripe; do
  [ -f "$f" ] && { mkdir -p "$D/secrets/$(dirname "$f")"; cp -p "$f" "$D/secrets/$f"; }; done
[ -d ~/.ssh ] && ls ~/.ssh | grep -q nala && tar -czf "$D/secrets/ssh_nala_keys.tgz" -C ~/.ssh $(ls ~/.ssh | grep nala)
echo "$(find "$D/secrets" -type f | wc -l | tr -d ' ') files"

say "6 DNS and bronze"
for r in "A yachtpedigree.com" "CNAME www.yachtpedigree.com" "TXT asuid.yachtpedigree.com" "TXT asuid.www.yachtpedigree.com" "NS yachtpedigree.com"; do
  echo "$r -> $(dig +short @1.1.1.1 $r | tr '\n' ' ')"; done > "$D/dns/records.txt"
tar -czf "$D/bronze/bronze_local.tgz" bronze_local data/curation
echo "bronze: $(du -h "$D/bronze/bronze_local.tgz" | cut -f1)"

say "7 restore guide, checksums, copy to Azure"
cat > "$D/RESTORE.md" <<EOF
# Nala flashback $TS — how to restore
Taken while yachtpedigree.com ran on $RG ($APP, image $IMG, database $DBS). Git tag: flashback-$TS ($(cut -c1-7 "$D/git/HEAD.txt")).

- Database: \`pg_restore --no-owner --clean --if-exists -d "<admin url>/nala" db/nala.dump\` (counts to compare: db/counts.txt).
  Second option (35 days): Azure point-in-time restore of $DBS to a new server: \`az postgres flexible-server restore\`.
- Code: \`git clone git/nala.bundle nala-restored\`, or \`git checkout flashback-$TS\`; uncommitted work: git/uncommitted.diff; untracked files (may hold secrets): secrets/untracked_files.tgz.
- App: image/image.txt names the image (GHCR keeps it). Offline copy: image/nala-web.oci.tar (OCI layout; \`docker load -i\` on Docker 25+, or skopeo).
  Put it back: \`infra/envs/live/deploy_app.sh <git sha>\`.
- Azure: Terraform code is in git (infra/envs/live); state + variables in secrets/. \`azure/\` has ARM exports and JSON of the app, environment,
  domains, certificates, PostgreSQL (server, firewall, parameters), storage, networks and security groups, for live and old prod.
- Secrets: secrets/ (.env.live has the database passwords, .env.stripe the Stripe test keys). Private: never upload or commit.
- DNS (Cloudflare): dns/records.txt. Bronze source files: bronze/bronze_local.tgz.
EOF
( cd "$D" && find . -type f ! -name SHA256SUMS -print0 | xargs -0 shasum -a 256 > SHA256SUMS )
KEY=$(az storage account keys list -n "$SA" -g "$RG" --query "[0].value" -o tsv)
for p in db git image azure dns bronze; do   # every folder except secrets/, named one by one
  az storage blob upload-batch --account-name "$SA" --account-key "$KEY" -d backups --destination-path "flashback_$TS/$p" -s "$D/$p" --only-show-errors -o none; done
for f in RESTORE.md SHA256SUMS; do
  az storage blob upload --account-name "$SA" --account-key "$KEY" -c backups -n "flashback_$TS/$f" -f "$D/$f" --only-show-errors -o none; done
say "DONE: $D ($(du -sh "$D" | cut -f1)); non-secret copy in $SA/backups/flashback_$TS/"
