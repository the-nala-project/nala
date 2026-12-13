#!/bin/bash
# Live: powerboats out of the sail pages. Run only as: infra/envs/live/mutate.sh bash data/curation/power_fix_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/sabre_power.sql &&
psql "$(admin_url nala)" -X -P pager=off -f data/curation/power_not_sail.sql &&
psql "$(admin_url nala)" -X -P pager=off -f data/curation/power_sail_second.sql &&
psql "$(admin_url nala)" -X -P pager=off -f data/curation/shannon_38_ithaca.sql &&
psql "$(admin_url nala)" -X -P pager=off -f data/curation/shannon_43_refit.sql
