#!/bin/bash
# Live: build migration 99's index now, during the Dec 30 2026 outage, instead of waiting for the next full release (BJ's word needed).
# Adds an index only; no data changes. CONCURRENTLY: the table stays readable and writable while it builds. The migration's
# CREATE INDEX IF NOT EXISTS then finds it already there. Run only as: infra/envs/live/mutate.sh bash data/curation/ais_night_index_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
Q() { psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -c "$1"; }
echo "== stopping long reads first, so the build has the disk"
Q "SELECT pid, pg_cancel_backend(pid) FROM pg_stat_activity WHERE state <> 'idle' AND pid <> pg_backend_pid() AND datname = 'nala' AND now() - query_start > interval '60 seconds' AND query ~* '^\s*(select|with)'"
echo "== building the index ($(date +%H:%M))"
PGOPTIONS="-c statement_timeout=0" Q "CREATE INDEX CONCURRENTLY IF NOT EXISTS ais_position_night ON bronze.ais_position (mmsi, day) INCLUDE (night_lat, night_lon)"
Q "SELECT indisvalid AS ready FROM pg_index WHERE indexrelid = 'bronze.ais_position_night'::regclass"
echo "== vacuum, so the index alone answers ($(date +%H:%M))"
Q "VACUUM (ANALYZE) bronze.ais_position"
echo "== done $(date +%H:%M)"
