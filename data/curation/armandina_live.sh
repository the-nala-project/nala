#!/bin/bash
# Live: ARMANDINA, 1979 Shannon 38 ketch cutter, film on the class (and on her record if she is on file) (BJ Dec 30 2026). Run only as: infra/envs/live/mutate.sh bash data/curation/armandina_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/armandina_2026-12-30.sql
