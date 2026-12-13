#!/bin/bash
# Live: the Swan 57 KAIROS refit film. Run only as: infra/envs/live/mutate.sh bash data/curation/swan57_kairos_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/swan57_kairos_2026-12-12.sql
