#!/bin/bash
# Live: merge AVALON's two records into one (BJ Jan 1 2027 "yes"). A merge: run only with BEFORE=1 (complete backup first):
#   BEFORE=1 infra/envs/live/mutate.sh bash data/curation/avalon_merge_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/avalon_merge.sql
