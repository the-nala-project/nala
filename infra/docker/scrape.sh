#!/bin/bash
# The scraper runner (Container Apps job job-scrape-nala-live, wakes every 30 minutes): runs whatever is due in the schedule
# (ref.claim_scrape, migration 88; console Admin tab), one at a time, and records success or failure in bronze.scrape_run.
# A schedule holds only a scraper id and its timing. What a scraper is: code/scrapers.txt and the functions below.
#   broker  fetch listings in scope (site policy, polite fetching) -> blob scrape/incoming/<run>/<site>/ -> load (PROPOSED facts)
#           -> only when loaded: scrape/loaded/<run>/<site>/ (lifecycle rule deletes after 10 days). Not loaded: stays in incoming/.
#   ais     NOAA day files not read yet (bronze.ais_day; every AIS_EVERY-th day since AIS_FROM), newest first, AIS_DAYS per run;
#           before 2025 only our matched boats are kept (tools/ais_positions.py); only adds rows. BJ Dec 9 2026: 2015, every day, 20.
# Environment: DATABASE_URL (loader login), LIMIT (pages per site), STORAGE_ACCOUNT + IDENTITY_ENDPOINT/IDENTITY_HEADER/
#   AZURE_CLIENT_ID; or STORAGE_DIR=<folder> instead of Azure (staging test on the Mac).
set -uo pipefail
LIMIT=${LIMIT:-1000}; AIS_DAYS=${AIS_DAYS:-20}; AIS_FROM=${AIS_FROM:-2015}; AIS_EVERY=${AIS_EVERY:-1}
AIS_CATCHUP_MIN=${AIS_CATCHUP_MIN:-60}   # BJ Dec 9 2026, "20 crawls a day": while days are left, the next AIS run is due this many
                                         # minutes on (the job wakes every 30, so about 20 runs a day); caught up, back to daily
cd "${APP_DIR:-/app}" || exit 1
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT
log() { echo "$(date -u +%H:%M:%S) $*"; }
sql() { psql "$DATABASE_URL" -X -qAt -F '|' -v ON_ERROR_STOP=1 "$@"; }

token() { curl -sf -H "X-IDENTITY-HEADER: $IDENTITY_HEADER" \
  "$IDENTITY_ENDPOINT?api-version=2019-08-01&client_id=$AZURE_CLIENT_ID&resource=https://storage.azure.com/" | jq -r .access_token; }
blob_url() { echo "https://$STORAGE_ACCOUNT.blob.core.windows.net/scrape/$1"; }
put() {   # put <local file> <blob path>
  if [ -n "${STORAGE_DIR:-}" ]; then mkdir -p "$STORAGE_DIR/$(dirname "$2")" && cp "$1" "$STORAGE_DIR/$2"; return; fi
  curl -sf -X PUT -T "$1" -H "Authorization: Bearer $TOKEN" -H "x-ms-version: 2023-11-03" -H "x-ms-blob-type: BlockBlob" "$(blob_url "$2")" >/dev/null
}
del() {   # del <blob path>
  if [ -n "${STORAGE_DIR:-}" ]; then rm -f "$STORAGE_DIR/$1"; return; fi
  curl -sf -X DELETE -H "Authorization: Bearer $TOKEN" -H "x-ms-version: 2023-11-03" "$(blob_url "$1")" >/dev/null
}
epoch() { date -u -d "$1" +%s 2>/dev/null || date -u -j -f '%Y-%m-%d %H:%M:%S' "$1 00:00:00" +%s; }   # GNU, or the Mac

# a runner sets MSG, FETCHED, ADDED and returns 0 (success) or 1 (failure)
run_broker() {   # <site> <sitemap filter>
  local SITE=$1 FILTER=$2 HOST DIR RUN F B BEFORE
  RUN=$(date -u +%Y-%m-%d_%H%M); HOST=$(echo "$SITE" | sed -E 's#https?://##; s#/.*##'); DIR="bronze_local/$HOST"
  mkdir -p "$DIR"
  collector fetch --site "$SITE" --filter "$FILTER" --limit "$LIMIT" 2> "$WORK/log" || { MSG="fetch failed: $(tail -2 "$WORK/log")"; return 1; }
  FETCHED=$(find "$DIR" -name '*.html' | wc -l | tr -d ' ')
  [ "$FETCHED" -gt 0 ] || { MSG="no listing page came back: the site changed, or refuses us"; return 1; }
  [ -n "${STORAGE_DIR:-}" ] || TOKEN=$(token) || { MSG="no storage token"; return 1; }
  for F in "$DIR"/*; do put "$F" "incoming/$RUN/$HOST/$(basename "$F")" || { MSG="upload failed: $(basename "$F")"; return 1; }; done
  BEFORE=$(sql -c "SELECT clock_timestamp()") || { MSG="database did not answer"; return 1; }
  for B in load gear systems engines; do
    collector "$B" --dir "$DIR" --commit > "$WORK/log" 2>&1 || { MSG="$B failed: $(tail -2 "$WORK/log") (pages kept in incoming/$RUN/$HOST/)"; return 1; }
  done
  ADDED=$(sql -c "SELECT count(*) FROM core.claim WHERE recorded_from >= '$BEFORE' AND status = 'proposed'")
  for F in "$DIR"/*; do B=$(basename "$F"); put "$F" "loaded/$RUN/$HOST/$B" && del "incoming/$RUN/$HOST/$B"; done
  MSG="$FETCHED pages, $ADDED new facts to review"
}

run_ais() {
  local HOST=https://noaaocm.blob.core.windows.net/ais Y D DAYS LEFT NEWEST RC
  sql -c "SELECT DISTINCT value_text FROM core.claim WHERE attribute = 'mmsi' AND status = 'accepted' AND recorded_to IS NULL" > "$WORK/mmsi" || { MSG="could not read our boats"; return 1; }
  [ -s "$WORK/mmsi" ] || { MSG="no boats with an MMSI"; return 1; }
  sql -c "SELECT day FROM bronze.ais_day" > "$WORK/have" || { MSG="could not read the days on file"; return 1; }
  : > "$WORK/noaa"
  for Y in $(seq "$AIS_FROM" "$(date -u +%Y)"); do
    curl -sf -m 120 "$HOST?restype=container&comp=list&prefix=csv2/csv$Y/ais-" | grep -oE "ais-$Y-[0-9]{2}-[0-9]{2}\.csv\.zst" | cut -c5-14 >> "$WORK/noaa"
  done
  NEWEST=$(sort -r "$WORK/noaa" | head -1)
  [ -n "$NEWEST" ] || { MSG="NOAA's file list did not answer (moved again?)"; return 1; }
  sort -ru "$WORK/noaa" | grep -vxFf "$WORK/have" | while read -r D; do if [ "$AIS_EVERY" = 1 ] || [ $(($(epoch "$D") / 86400 % AIS_EVERY)) = 0 ]; then echo "$D"; fi; done > "$WORK/todo"
  LEFT=$(wc -l < "$WORK/todo" | tr -d ' '); FETCHED=0; ADDED=0
  [ "$LEFT" -gt 0 ] || { MSG="nothing new; NOAA's newest day is $NEWEST"; return 0; }
  DAYS=$(head -"$AIS_DAYS" "$WORK/todo"); rm -f "$WORK/out.csv" "$WORK/out.csv.days"; : > "$WORK/out.csv"; : > "$WORK/out.csv.days"
  python3 -I "${AIS_TOOL:-/app/ais_positions.py}" "$WORK/out.csv" "$WORK/mmsi" "$WORK" $DAYS 2> "$WORK/log"; RC=$?
  FETCHED=$(wc -l < "$WORK/out.csv.days" | tr -d ' ')
  [ "$FETCHED" -gt 0 ] || { MSG="no day could be read: $(tail -2 "$WORK/log")"; return 1; }
  ADDED=$(sql <<SQL
BEGIN;
SET LOCAL timezone = 'UTC';
CREATE TEMP TABLE p (LIKE bronze.ais_position) ON COMMIT DROP;
\copy p (mmsi, day, fixes, first_at, first_lat, first_lon, last_at, last_lat, last_lon, night_lat, night_lon, max_sog, ours) FROM '$WORK/out.csv' WITH (FORMAT csv)
WITH i AS (INSERT INTO bronze.ais_position (mmsi, day, fixes, first_at, first_lat, first_lon, last_at, last_lat, last_lon, night_lat, night_lon, max_sog, ours)
  SELECT mmsi, day, fixes, first_at, first_lat, first_lon, last_at, last_lat, last_lon, night_lat, night_lon, max_sog, ours
    FROM p WHERE mmsi ~ '^[0-9]{9}$' ON CONFLICT (mmsi, day) DO NOTHING RETURNING 1) SELECT count(*) FROM i;
CREATE TEMP TABLE d (day date, positions int, ours_only int) ON COMMIT DROP;
\copy d FROM '$WORK/out.csv.days' WITH (FORMAT csv)
INSERT INTO bronze.ais_day (day, positions, ours_only) SELECT day, positions, ours_only = 1 FROM d ON CONFLICT (day) DO NOTHING;
COMMIT;
SQL
) || { MSG="the positions did not load"; return 1; }
  MSG="$FETCHED days, $ADDED positions added; $((LEFT - FETCHED)) days still to catch up; NOAA's newest day is $NEWEST"
  if [ $((LEFT - FETCHED)) -gt 0 ]; then
    sql -c "UPDATE ref.scrape_schedule SET next_run = LEAST(next_run, now() + interval '$AIS_CATCHUP_MIN minutes')
             WHERE scraper = 'ais-noaa' AND deleted_at IS NULL AND NOT paused" >/dev/null || MSG="$MSG; could not book the next catch-up run"
  fi
  [ $RC = 0 ] || { MSG="$MSG; some days failed: $(grep -m1 failed "$WORK/log")"; return 1; }
}

FAILED=0
while [ $SECONDS -lt 5400 ]; do   # the job is stopped at 4 hours: start nothing new after 90 minutes, the next wake-up takes it
  CLAIM=$(sql -c "SELECT o_run, o_scraper FROM ref.claim_scrape()") || { log "cannot read the schedule"; exit 1; }
  [ -n "$CLAIM" ] || break
  ID=${CLAIM%%|*}; SCRAPER=${CLAIM#*|}; MSG=""; FETCHED=""; ADDED=""; ST=ok
  IFS='|' read -r _ _ RUNNER ARGS <<< "$(grep "^$SCRAPER|" "${SCRAPERS:-scrapers.txt}")"
  log "== $SCRAPER (run $ID)"
  case "$RUNNER" in
    broker) run_broker $ARGS || ST=failed;;
    ais)    run_ais || ST=failed;;
    *)      MSG="this version has no scraper with that id"; ST=failed;;
  esac
  [ $ST = ok ] || FAILED=$((FAILED + 1))
  log "$ST: $MSG"
  MSG=$(printf %s "$MSG" | tr '\n' ' ')
  sql -v id="$ID" -v st="$ST" -v f="$FETCHED" -v a="$ADDED" -v m="${MSG:0:600}" <<'SQL' || FAILED=$((FAILED + 1))
UPDATE bronze.scrape_run SET status = :'st', finished_at = now(), fetched = NULLIF(:'f', '')::int, added = NULLIF(:'a', '')::int, message = :'m' WHERE run_id = :id;
SQL
done
[ $FAILED = 0 ]
