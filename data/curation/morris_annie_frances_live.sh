#!/bin/bash
# Load 9 (approved by BJ Dec 13 2026, "Yes, all of it"): Morris Annie class, five boats moved to it, thirteen added.
#   infra/envs/live/mutate.sh bash data/curation/morris_annie_frances_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/morris_annie_frances.sql
