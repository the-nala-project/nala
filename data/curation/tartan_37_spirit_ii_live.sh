#!/bin/bash
# Live: SPIRIT II, a 1980 Tartan 37, and the Lady K centerboard film. Run only as: infra/envs/live/mutate.sh bash data/curation/tartan_37_spirit_ii_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/tartan_37_spirit_ii.sql
