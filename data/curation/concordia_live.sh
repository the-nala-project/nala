#!/usr/bin/env bash
# The Nala Project: the Concordia 39 and 41, their builders and 26 boats on live (BJ Dec 16 2026). Adds only. Run:
#   infra/envs/live/mutate.sh bash data/curation/concordia_live.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
. infra/envs/live/lib.sh
guarded || die "run it through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/concordia.sql || die "stopped: nothing was changed"
