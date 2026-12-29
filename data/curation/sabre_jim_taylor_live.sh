#!/bin/bash
# Live: Jim Taylor named as designer on the sailing Sabres he drew (BJ Dec 14 2026, "Yes, use them"). Run only as: infra/envs/live/mutate.sh bash data/curation/sabre_jim_taylor_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/sabre_jim_taylor.sql
