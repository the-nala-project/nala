#!/bin/bash
# Curation replay (decision 71). Run from ~/nala-project.
#   db/curation/replay.sh export          from LIVE (BJ curates on live since Nov 30 2026): writes data/curation/replay.json (all of BJ's decisions, natural keys)
#   db/curation/replay.sh import [FILE]   on the database DATABASE_URL points at (prod via infra/envs/prod/with_prod_db.sh):
#                                         re-applies them; prints what was applied, already done, or not found
set -euo pipefail
cd "$(dirname "$0")/../.."
case "${1:-}" in
  export)
    mkdir -p data/curation
    LIVE_URL=$(bash -c '. infra/envs/live/lib.sh >/dev/null; admin_url nala')
    psql "$LIVE_URL" -X -v ON_ERROR_STOP=1 -q -f db/curation/export.sql > data/curation/replay.json.new
    mv data/curation/replay.json.new data/curation/replay.json
    python3 -c "import json; d=json.load(open('data/curation/replay.json')); print({k: len(v) for k, v in d.items() if isinstance(v, list)})" ;;
  import)
    f="${2:-data/curation/replay.json}"
    # the file is ~12 MB: load it into a temporary table (read as one raw line), then replay from there
    psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -q -At <<SQL
CREATE TEMP TABLE replay_file (doc text);
\copy replay_file FROM '$f' WITH (FORMAT csv, QUOTE E'\x01', DELIMITER E'\x02')
SELECT jsonb_pretty(core.replay_curation(doc::jsonb)) FROM replay_file;
SQL
    ;;
  *) echo "usage: db/curation/replay.sh export | import [file]"; exit 1 ;;
esac
