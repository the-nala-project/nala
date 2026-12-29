#!/bin/bash
# Live: JESS CONN, the first Nordhavn 80 (now KESTREL), and the Nordhavn 80 class (BJ Dec 29 2026). Adds only.
# Run only as: infra/envs/live/mutate.sh bash data/curation/jess_conn_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/jess_conn.sql
