#!/bin/bash
# Live: the Mason 43 and Mason 44 classes, their boats and the films. Run only as: infra/envs/live/mutate.sh bash data/curation/mason_43_44_live.sh
# Run after the website release that keeps /class/ta-shing-44 working (it opens Mason 44).
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/mason_43_44.sql
