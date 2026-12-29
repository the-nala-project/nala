#!/bin/bash
# Change the live database's compute size. BJ, Dec 14 2026: "Yes, move it up" (B2s until the releases are done, then back to B1ms).
# Run only as: infra/envs/live/mutate.sh bash data/curation/live_db_size.sh Standard_B2s
# Keep infra/envs/live/main.tf sku_name the same, or the next release would change it back.
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
case "$1" in Standard_B2s|Standard_B1ms) ;; *) die "size must be Standard_B2s or Standard_B1ms";; esac
az postgres flexible-server update -g rg-nala-live -n psql-nala-live-20da7d --tier Burstable --sku-name "$1" --yes \
  --query '{size:sku.name,state:state}' -o json || die "the size did not change"
for i in $(seq 1 40); do
  curl -fsS -m 20 https://yachtpedigree.com/healthz >/dev/null 2>&1 \
    && psql "$(admin_url nala)" -X -Atc 'select 1' >/dev/null 2>&1 && { echo "site and database answer"; exit 0; }
  sleep 10
done
die "the site or the database did not answer within 7 minutes"
