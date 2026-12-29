#!/bin/bash
# Run: caffeinate -i infra/envs/live/mutate.sh bash data/curation/souwester_42_free_spirit_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/souwester_42_free_spirit.sql
