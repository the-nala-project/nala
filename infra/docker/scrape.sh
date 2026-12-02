#!/bin/bash
# Scheduled scrape (Container Apps job job-scrape-nala-live; BJ Nov 30 2026):
#   1. fetch each broker site's listings in scope (sail and power; site policy and polite fetching as always)
#   2. put the pages in blob  scrape/incoming/<run>/<site>/   (they are in Azure even if loading fails)
#   3. load them into the database (listings, equipment, engines: all PROPOSED facts for the curator)
#   4. only when a site loaded: move its pages to  scrape/loaded/<run>/<site>/ , which a lifecycle rule deletes after 10 days
#      (BJ: keep raw pages until they are in the database, plus 10 days). A site that failed stays in incoming/.
# Environment: SITES (space-separated "https-url|sitemap-filter" entries, filter default "inventory"), LIMIT (pages per site), DATABASE_URL (secret, loader login),
#   STORAGE_ACCOUNT + IDENTITY_ENDPOINT/IDENTITY_HEADER/AZURE_CLIENT_ID (managed identity for Storage).
#   STORAGE_DIR=<folder> instead of Azure (staging test on the Mac): same layout on local disk.
set -uo pipefail
RUN=$(date -u +%Y-%m-%d_%H%M)
LIMIT=${LIMIT:-400}
cd "${APP_DIR:-/app}"
log() { echo "$(date -u +%H:%M:%S) $*"; }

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
[ -n "${STORAGE_DIR:-}" ] || TOKEN=$(token)

FAILED=0
for ENTRY in $SITES; do
  SITE=${ENTRY%%|*}; FILTER=inventory; [ "$ENTRY" != "$SITE" ] && FILTER=${ENTRY#*|}
  HOST=$(echo "$SITE" | sed -E 's#https?://##; s#/.*##'); DIR="bronze_local/$HOST"; mkdir -p "$DIR"
  log "== $HOST: fetch (sitemap filter '$FILTER', limit $LIMIT)"
  if ! collector fetch --site "$SITE" --filter "$FILTER" --limit "$LIMIT" 2> "/tmp/fetch_$HOST.log"; then
    log "fetch failed for $HOST: $(tail -2 /tmp/fetch_$HOST.log)"; FAILED=$((FAILED + 1)); continue
  fi
  N=$(find "$DIR" -name '*.html' | wc -l | tr -d ' '); log "$N pages fetched"
  [ "$N" -gt 0 ] || continue
  [ -n "${STORAGE_DIR:-}" ] || TOKEN=$(token)   # a fresh token per site (long runs)
  for F in "$DIR"/*; do put "$F" "incoming/$RUN/$HOST/$(basename "$F")" || { log "upload failed: $F"; FAILED=$((FAILED + 1)); continue 2; }; done
  log "in Azure: incoming/$RUN/$HOST/"
  if collector load --dir "$DIR" --commit && collector gear --dir "$DIR" --commit && collector systems --dir "$DIR" --commit && collector engines --dir "$DIR" --commit; then
    for F in "$DIR"/*; do
      B=$(basename "$F"); put "$F" "loaded/$RUN/$HOST/$B" && del "incoming/$RUN/$HOST/$B"
    done
    log "loaded into the database; pages moved to loaded/$RUN/$HOST/ (deleted after 10 days)"
  else
    log "LOAD FAILED for $HOST: pages stay in incoming/$RUN/$HOST/ until they are loaded"; FAILED=$((FAILED + 1))
  fi
done
log "run $RUN finished: $FAILED site(s) with problems"
exit $(( FAILED > 0 ))
