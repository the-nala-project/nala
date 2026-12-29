#!/bin/bash
# Live: the name SPIRIT OF CALLISTO on the 2013 Spirit 42 gaff yawl (BJ Dec 29 2026). Adds only.
# Run only as: infra/envs/live/mutate.sh bash data/curation/spirit_of_callisto_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/spirit_of_callisto.sql
