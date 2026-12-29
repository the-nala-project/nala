#!/bin/bash
# Live: Dieter Empacher, the New York 40 (Palmer Johnson 40) with Doug Peterson, Brewer 12.8 and Brewer 44 with their boats,
# KAIROS (Swan 57 hull 43) and Yachtwerft Glückstadt (BJ Dec 29 2026: "3 4 5 7 8"). Adds only.
# Run only as: infra/envs/live/mutate.sh bash data/curation/dec29_designers_classes_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/dec29_designers_classes.sql
