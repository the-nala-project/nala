#!/bin/bash
# Live: Shannon 51 strays + SHAMROCK (BJ, Dec 28 2026). Merges: run only as BEFORE=1 infra/envs/live/mutate.sh bash data/curation/shannon_51_shamrock_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/shannon_51_shamrock.sql
