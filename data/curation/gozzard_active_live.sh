#!/bin/bash
# Live: Gozzard Yachts and Pacific Seacraft still in business. Run only as: infra/envs/live/mutate.sh bash data/curation/gozzard_active_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/gozzard_active_2026-12-12.sql
