#!/bin/bash
# Ship the committed release to live, non-interactively (the 8 release steps in SAVEPOINT.md):
#   0 rehearsal + page check  1 git push  2 build images on GitHub (web + collector)  3 complete backup (when the release ends)
#   4+5 up.sh, once (scraper image; refuses any plan that destroys something; new migrations; logins; no restart of the web app)
#   6 data steps on live  7 deploy the new web image (the only restart)  8 every public page compared with before.
# The site is watched all through, and the release fails out loud if it did not answer.
# Deliberately NOT run: uscg/canada FLEET (waits on BJ's decision about the mixed sail/power "C" groups).
# Small page or code change: quick.sh, not this (BJ Dec 15 2026). This one is for major point releases and database changes.
#   POINT=1 infra/envs/live/release.sh    point release (code + migrations only): skips step 6 (data)
# BJ's standing rule (Dec 3 2026, changed Dec 9 2026): a complete backup of the entire environment after every push, never skipped.
#   infra/envs/live/release.sh            Log: ~/nala-backups/release_<time>.log
set -euo pipefail
. "$(dirname "$0")/lib.sh"
if [ -z "${NALA_RELEASE_LOG:-}" ]; then export NALA_RELEASE_LOG="$BK/release_$(date +%Y-%m-%d_%H%M).log"; exec > >(tee -a "$NALA_RELEASE_LOG") 2>&1; fi; LOG=$NALA_RELEASE_LOG
cd "$ROOT"
BR=$(git rev-parse --abbrev-ref HEAD); SHA=$(git rev-parse HEAD)
[ -z "$(git status --porcelain --untracked-files=no -- code db infra/docker .github data/curation)" ] || die "uncommitted changes in code/db/data: commit them first"
command -v gh >/dev/null && gh auth status >/dev/null 2>&1 || die "GitHub CLI not signed in: run 'gh auth login' once"
unset PAGES_JSON NO_REHEARSAL REHEARSAL_PORT   # a release always rehearses
say "release $SHA ($BR)"

home_yards() { curl -s --max-time 60 "https://yachtpedigree.com/?r=$RANDOM" | grep -o 'class="yard">[^<]*' | sort -u; }
YARDS_BEFORE=$(home_yards)
[ -n "$YARDS_BEFORE" ] || die "home page yards could not be read"
if ! guarded; then export KEEP_LIVE="$BK/release_before_$$.json"; say "0 page check: stops here, before anything changes, if anything would drop off a public page"; "$HERE/page_check.sh"; fi
mutate_guard "$@"   # SOP: complete backup when this ends (even if it fails)
SNAP="$BK/pages_$(date +%Y-%m-%d_%H%M)"; mkdir -p "$SNAP"
# live was read once, by the page check; a rehearsal does not read the site itself, so then it is read here (Dec 15 2026: not twice)
if [ -s "${KEEP_LIVE:-}" ]; then mv "$KEEP_LIVE" "$SNAP/before.json"
else say "every public page as it is now, for step 8"; python3 -I tools/page_snap.py snap https://yachtpedigree.com "$SNAP/before.json"; fi
python3 -I tools/page_snap.py watch https://yachtpedigree.com "$SNAP/down.log" 7200 & WATCH=$!; trap 'kill $WATCH 2>/dev/null || true' EXIT
say "1 push";                    git push origin "$BR"
SHA=$(git rev-parse HEAD)   # what was pushed is what gets built and deployed (Dec 15 2026: commits made during the page check left the images unbuilt)
say "2 build images on GitHub (several minutes)"
gh workflow run images --ref "$BR"; sleep 15
RUN=$(gh run list --workflow images --branch "$BR" --limit 1 --json databaseId -q '.[0].databaseId')
gh run watch "$RUN" --exit-status >/dev/null || die "image build failed: gh run view $RUN --log-failed"
[ "$(gh run view "$RUN" --json headSha -q .headSha)" = "$SHA" ] || die "image build $RUN is not for $SHA"
echo "images built: nala-web, nala-collector, nala-pgdump :$SHA"

say "4+5 scraper image, infrastructure, migrations (up.sh)"
# set first: a new job setting never runs with an old scraper image, and up.sh is needed only once
if grep -q '^collector_image' "$HERE/terraform.tfvars"; then
  sed -i '' "s|^collector_image .*|collector_image = \"ghcr.io/the-nala-project/nala-collector:$SHA\"|" "$HERE/terraform.tfvars"
else echo "collector_image = \"ghcr.io/the-nala-project/nala-collector:$SHA\"" >> "$HERE/terraform.tfvars"; fi
NO_RESTART=1 "$HERE/up.sh"

export DATABASE_URL; DATABASE_URL=$(admin_url nala)
if [ "${POINT:-0}" = 1 ]; then say "6 data on live: skipped (point release)"; else
say "6 data on live (no fleet steps)"
SITES=(hinckleybrokerage.com www.wellingtonyachts.com www.curtisstokes.net knot10.com www.northpointyachtsales.com www.crusaderyachts.com)
export DATABASE_URL; DATABASE_URL=$(admin_url nala)
C() { cargo run -q --release --manifest-path code/Cargo.toml -p collector -- "$@"; }
C uscg load --file bronze_local/uscg/vesdocNov26Rtab.txt --replace --commit
C uscg match --commit
C catalog --commit
# twice: the first run creates designs new to live from their curator facts (e.g. Talaria 40), the second links the
# catalog groups to them (the same as rebuild step 11b)
db/curation/replay.sh import > "$BK/replay_release_1.json"; tail -c 600 "$BK/replay_release_1.json"
db/curation/replay.sh import > "$BK/replay_release_2.json"; tail -c 600 "$BK/replay_release_2.json"
C gear --commit --dir $(printf 'bronze_local/%s ' "${SITES[@]}")
C engines --commit --dir $(printf 'bronze_local/%s ' "${SITES[@]}")
fi

say "7 deploy the new web app";  "$HERE/deploy_app.sh" "$SHA"

if az containerapp show -n ca-curators-nala-live -g "$(out resource_group)" -o none 2>/dev/null; then
  say "7b curators app"; az containerapp update -n ca-curators-nala-live -g "$(out resource_group)" --image "ghcr.io/the-nala-project/nala-web:$SHA" -o none; fi

if [ "${POINT:-0}" = 1 ]; then   # the same code on the same data was read whole in step 0: now only the main pages (BJ Dec 15 2026)
  say "8 the main pages compared with before the release"; python3 -I tools/page_snap.py main "$SNAP/pages.json"
  python3 -I -c 'import json, sys; b, k = json.load(open(sys.argv[1])), json.load(open(sys.argv[2])); json.dump({p: b[p] for p in k if p in b}, open(sys.argv[1], "w"))' "$SNAP/before.json" "$SNAP/pages.json"
else say "8 every public page compared with before the release"; fi
python3 -I tools/page_snap.py snap https://yachtpedigree.com "$SNAP/after.json" "$SNAP/before.json"
python3 -I tools/page_snap.py diff "$SNAP/before.json" "$SNAP/after.json" > "$SNAP/lost" && RC=0 || RC=$?
[ $RC -le 1 ] || die "the pages could not be compared"
LC_ALL=C sort -u "$SNAP/lost" > "$SNAP/l"; LC_ALL=C sort -u "${APPROVED_DROPS:-/dev/null}" > "$SNAP/ok"
LOST=$(LC_ALL=C comm -23 "$SNAP/l" "$SNAP/ok"); kill $WATCH 2>/dev/null || true

say "RELEASED $SHA"
psql "$DATABASE_URL" -X -c "SELECT (SELECT count(*) FROM core.entity WHERE entity_type='hull' AND merged_into IS NULL) AS hulls, (SELECT count(*) FROM core.entity WHERE entity_type='design' AND merged_into IS NULL) AS designs, (SELECT max(version) FROM _sqlx_migrations) AS last_migration"
for p in / /pricing /healthz; do printf '%-10s %s\n' "$p" "$(curl -s -o /dev/null -w '%{http_code}' --max-time 30 https://yachtpedigree.com$p)"; done
GONE=$(comm -23 <(echo "$YARDS_BEFORE") <(home_yards))
echo "Log: $LOG"
[ -z "$GONE" ] || die "YARDS GONE FROM THE HOME PAGE: $GONE"
echo "home page yards: none lost"
if [ -s "$SNAP/down.log" ]; then echo "THE SITE DID NOT ANSWER (or took over 10 s):"; cat "$SNAP/down.log"; else echo "site watched every 5 seconds: it always answered"; fi
[ -z "$LOST" ] || die "GONE FROM PUBLIC PAGES (before: $SNAP/before.json):
$LOST"
echo "public pages compared in step 8: nothing lost, Chuck Paine section whole"
[ ! -s "$SNAP/down.log" ] || die "the site was down or slow during the release (above)"
