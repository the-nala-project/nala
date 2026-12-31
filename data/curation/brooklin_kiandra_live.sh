#!/bin/bash
# Live: Brooklin Boat Yard as a builder and KIANDRA (2025, Mark Fitzgerald), a one-off class in Future classics (BJ Dec 31 2026). Adds only.
# Run only as: infra/envs/live/mutate.sh bash data/curation/brooklin_kiandra_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/brooklin_kiandra.sql
