#!/bin/bash
# Scrapers, AIS and class growth on LIVE, read-only (the live database opens read-only outside mutate.sh). Changes nothing.
set -uo pipefail
. "$(dirname "$0")/../infra/envs/live/lib.sh"
psql "$(admin_url nala)" -X -q -v ON_ERROR_STOP=0 -f "$(dirname "$0")/health_check.sql"
