#!/bin/bash
# Load 3 (approved by BJ Dec 13 2026): Tartan 34C and 37 brochures, their covers on the builder card, PEGASUS film on the Tartan 37 page.
#   infra/envs/live/mutate.sh bash data/curation/tartan_load_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
set -e
LIVE=1 infra/envs/live/add_images.sh bronze_local/tartan_34c_brochure "Tartan 34C"
LIVE=1 infra/envs/live/add_images.sh bronze_local/tartan_37_brochure "Tartan 37"
DB=$(admin_url nala)
psql "$DB" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/tartan_brochures_yard.sql
psql "$DB" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/tartan_37_pegasus.sql
