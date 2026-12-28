#!/bin/bash
# Live: take back what "Shannon 51 (2000 on)" put on Shannon 51 (BJ Dec 28 2026). Run only as BEFORE=1 infra/envs/live/mutate.sh bash data/curation/shannon_51_unmodern_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/shannon_51_unmodern.sql
