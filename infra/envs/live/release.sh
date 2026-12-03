#!/bin/bash
# Ship the committed release to live, non-interactively (the 8 release steps in SAVEPOINT.md):
#   1 git push  2 build images on GitHub (web + collector)  3 complete backup (runs before 1)  4+5 up.sh (refuses any plan that
#   destroys something; runs new migrations; logins)  6 data steps on live  7 deploy the new web image  8 weekly scraper job.
# Deliberately NOT run: uscg/canada FLEET (waits on BJ's decision about the mixed sail/power "C" groups).
#   POINT=1 infra/envs/live/release.sh    point release (code + migrations only): skips step 6 (data)
# BJ's standing rule (Dec 3 2026): a complete backup of the entire environment before AND after every push, never skipped.
# The "before" one must succeed or nothing is pushed.
#   infra/envs/live/release.sh            Log: ~/nala-backups/release_<time>.log
set -euo pipefail
. "$(dirname "$0")/lib.sh"
LOG="$BK/release_$(date +%Y-%m-%d_%H%M).log"; exec > >(tee -a "$LOG") 2>&1
cd "$ROOT"
BR=$(git rev-parse --abbrev-ref HEAD); SHA=$(git rev-parse HEAD)
[ -z "$(git status --porcelain --untracked-files=no -- code db infra/docker .github data/curation)" ] || die "uncommitted changes in code/db/data: commit them first"
command -v gh >/dev/null && gh auth status >/dev/null 2>&1 || die "GitHub CLI not signed in: run 'gh auth login' once"
say "release $SHA ($BR)"

home_yards() { curl -s --max-time 60 "https://yachtpedigree.com/?r=$RANDOM" | grep -o 'class="yard">[^<]*' | sort -u; }
YARDS_BEFORE=$(home_yards)
[ -n "$YARDS_BEFORE" ] || die "home page yards could not be read"
say "0 page check: stops here, before anything changes, if anything would drop off a public page"; "$HERE/page_check.sh"
say "3 complete backup BEFORE the push"; "$HERE/backup_all.sh" before
say "1 push";                    git push origin "$BR"
say "2 build images on GitHub (several minutes)"
gh workflow run images --ref "$BR"; sleep 15
RUN=$(gh run list --workflow images --branch "$BR" --limit 1 --json databaseId -q '.[0].databaseId')
gh run watch "$RUN" --exit-status >/dev/null || die "image build failed: gh run view $RUN --log-failed"
echo "images built: nala-web, nala-collector, nala-pgdump :$SHA"

say "4+5 infrastructure + migrations (up.sh)";         "$HERE/up.sh"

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

say "8 weekly scraper job"
if grep -q '^collector_image' "$HERE/terraform.tfvars"; then
  sed -i '' "s|^collector_image .*|collector_image = \"ghcr.io/the-nala-project/nala-collector:$SHA\"|" "$HERE/terraform.tfvars"
else echo "collector_image = \"ghcr.io/the-nala-project/nala-collector:$SHA\"" >> "$HERE/terraform.tfvars"; fi
"$HERE/up.sh"

say "RELEASED $SHA"
psql "$DATABASE_URL" -X -c "SELECT (SELECT count(*) FROM core.entity WHERE entity_type='hull' AND merged_into IS NULL) AS hulls, (SELECT count(*) FROM core.entity WHERE entity_type='design' AND merged_into IS NULL) AS designs, (SELECT max(version) FROM _sqlx_migrations) AS last_migration"
for p in / /pricing /healthz; do printf '%-10s %s\n' "$p" "$(curl -s -o /dev/null -w '%{http_code}' --max-time 30 https://yachtpedigree.com$p)"; done
GONE=$(comm -23 <(echo "$YARDS_BEFORE") <(home_yards))
say "9 complete backup AFTER the push"; "$HERE/backup_all.sh" after || die "RELEASED, but the AFTER backup failed: run infra/envs/live/backup_all.sh after"
echo "Log: $LOG"
[ -z "$GONE" ] || die "YARDS GONE FROM THE HOME PAGE: $GONE"
echo "home page yards: none lost"
