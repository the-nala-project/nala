#!/bin/bash
# Live: the Alberg 37 class, its builder, the boats and the film; then the DREAMWEAVER film (Tartan 34C).
# Run only as: infra/envs/live/mutate.sh bash data/curation/alberg_37_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/alberg_37.sql || exit 1
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/tartan_34c_dreamweaver.sql
