#!/bin/bash
# Load 5 (approved by BJ Dec 13 2026): NALA and her three sister Lyman-Morse Seguin 52s.
#   infra/envs/live/mutate.sh bash data/curation/seguin_52_nala_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/seguin_52_nala.sql
