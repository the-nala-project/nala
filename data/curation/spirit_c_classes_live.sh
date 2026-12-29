#!/bin/bash
# Live: the Spirit C44, C50 and C65 classes, Sean McMillan their designer (BJ Dec 28 2026). Adds only, no boats, no pictures.
# Run only as: infra/envs/live/mutate.sh bash data/curation/spirit_c_classes_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/spirit_c_classes.sql
