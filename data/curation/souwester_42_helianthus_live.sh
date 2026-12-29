#!/bin/bash
# Run (backup first): BEFORE=1 caffeinate -i infra/envs/live/mutate.sh bash data/curation/souwester_42_helianthus_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/souwester_42_helianthus.sql
