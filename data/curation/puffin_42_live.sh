#!/bin/bash
# Live: the Puffin 42 class (Olivier van Meer; Scheepsbouw Kroes, VMG Yachtbuilders), PAPEGAAIDUIKER (1996) and the class film (BJ Dec 31 2026). Adds only.
# Run only as: infra/envs/live/mutate.sh bash data/curation/puffin_42_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/puffin_42.sql
