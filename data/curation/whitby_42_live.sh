#!/bin/bash
# Live: the Whitby 42 class, Ted Brewer, both yards and the boats, then her two pictures (drawing and photo, BJ Dec 15 2026).
# Run only as: infra/envs/live/mutate.sh bash data/curation/whitby_42_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
P=data/curation/whitby_42_pics
for f in whitby_42_header.jpg whitby_42_plan_line.png credits.csv; do [ -s "$P/$f" ] || die "missing $P/$f: nothing loaded"; done
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/whitby_42.sql || exit 1
LIVE=1 infra/envs/live/add_images.sh "$P" "Whitby 42"
