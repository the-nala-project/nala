#!/bin/bash
# Dec 27 2026, second batch (BJ: "do 2 3 4 5 6").
#   1. Bristol video classes: Bristol 35, 47.7, 54.4 with their films, two more Bristol 38.8 films, a 35.5 refit film on the
#      Bristol Yachts page (data/curation/bristol_video_classes_2026-12-27.sql, adds only, rerunnable)
#   2. SABRE=1 only: one Sabre 38 page (data/curation/sabre_38_one_page_2026-12-27.sql). Merges four classes: destructive,
#      so on live it needs BEFORE=1 (complete backup before) and BJ's yes after he has seen the staging boat list.
#   infra/envs/live/dec27b.sh                         -> staging, Bristol only
#   SABRE=1 infra/envs/live/dec27b.sh                 -> staging, Bristol and Sabre (shows the boats that move)
#   LIVE=1 infra/envs/live/dec27b.sh                  -> live, Bristol only
#   BEFORE=1 LIVE=1 SABRE=1 infra/envs/live/dec27b.sh -> live, both, complete backup first
set -euo pipefail
. "$(dirname "$0")/lib.sh"
if [ "${LIVE:-0}" = 1 ] && [ "${SABRE:-0}" = 1 ] && [ "${BEFORE:-0}" != 1 ]; then
  die "the Sabre 38 merge on live needs BEFORE=1 (complete backup before it). NOTHING was run."; fi
[ "${LIVE:-0}" != 1 ] || mutate_guard "$@"   # SOP: backup after; BEFORE=1 adds one before
cd "$ROOT"
export DATABASE_URL; DATABASE_URL=$(admin_url "$([ "${LIVE:-0}" = 1 ] && echo nala || echo nala_stage)")
Q() { psql "$DATABASE_URL" -X -P pager=off -v ON_ERROR_STOP=1 "$@"; }

say "1. Bristol video classes"
Q -f data/curation/bristol_video_classes_2026-12-27.sql
if [ "${SABRE:-0}" = 1 ]; then
  say "2. one Sabre 38 page"
  Q -f data/curation/sabre_38_one_page_2026-12-27.sql
fi
say "done"
