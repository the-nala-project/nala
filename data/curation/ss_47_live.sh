#!/usr/bin/env bash
# The Nala Project: the S&S 47 class with LOVE & WAR, SAUDADE and PROSPECT OF WHITBY on live (BJ Dec 30 2026: "3 47's will make a class").
# Adds only. Run:
#   infra/envs/live/mutate.sh bash data/curation/ss_47_live.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
. infra/envs/live/lib.sh
guarded || die "run it through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/ss_47.sql || die "stopped: nothing was changed"
