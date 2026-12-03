#!/bin/bash
# Freeze one State of the Fleet edition (gold.publish_fleet_edition): counts every class as of now and never recounts it.
#   infra/envs/live/publish_fleet.sh 2026 "USCG Merchant Vessels file, December 2026; Transport Canada register, December 2026"         -> staging
#   LIVE=1 infra/envs/live/publish_fleet.sh 2026 "..." ["BJ's headline"]                                                                 -> live (BJ's word)
# Load that month's USCG and Canada files first. Corrections later: INSERT INTO gold.fleet_erratum (edition, text).
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ "${LIVE:-0}" != 1 ] || mutate_guard "$@"   # SOP: backup before and after
[ $# -ge 2 ] || die "usage: publish_fleet.sh YEAR SOURCES [HEADLINE]"
DB=$(admin_url "$([ "${LIVE:-0}" = 1 ] && echo nala || echo nala_stage)")
say "State of the Fleet $1 -> $([ "${LIVE:-0}" = 1 ] && echo LIVE || echo staging)"
psql "$DB" -X -q -v ON_ERROR_STOP=1 -v y="$1" -v src="$2" -v head="${3:-}" <<'SQL'
SELECT gold.publish_fleet_edition(:y, :'src', NULLIF(:'head', '')) AS classes_frozen;
SQL
