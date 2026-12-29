#!/bin/bash
# BJ Dec 29 2026 ("all of them", "put everything on"): name the waiting registry size groups (decision 57) as their real models,
# through the console's own catalog action (as if BJ clicked each), splitting a group by build years where one length held
# several models, then run the registry fleet so the boats join their classes. Adds only.
# Models and years: Swan from Wikipedia's Nautor's Swan production table; Tartan from SailboatData's Tartan model list.
# Left waiting (not clear enough to name): Sabre's 2009-2015 groups (mostly power), Swan 54 and 64 ft, Tartan 36, 43 and
# 40 ft 2000-04, Shannon 54, and the Baltic one-offs other than the 47, 51 and 55.
#   infra/envs/live/catalog_dec29.sh          -> staging (nala_stage)
#   LIVE=1 infra/envs/live/catalog_dec29.sh   -> live, only as: infra/envs/live/mutate.sh env LIVE=1 infra/envs/live/catalog_dec29.sh
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ "${LIVE:-0}" != 1 ] || mutate_guard "$@"
cd "$ROOT"
export DATABASE_URL; DATABASE_URL=$(admin_url "$([ "${LIVE:-0}" = 1 ] && echo nala || echo nala_stage)")
C() { cargo run -q --release --manifest-path code/Cargo.toml -p collector -- "$@"; }

# cluster id | from year | to year | model. The first line of a cluster sets its own years; any further lines are copies of it.
PLAN='
3084|0|1979|Nautor Swan 36
3084|1980|9999|Nautor Swan 36 Frers
3085|0|1976|Nautor Swan 37
3085|1977|1990|Nautor Swan 371
3086|0|9999|Nautor Swan 38
3087|0|1980|Nautor Swan 39
3087|1981|9999|Nautor Swan 391
3088|0|1979|Nautor Swan 40
3088|1990|9999|Nautor Swan 40 Frers
3089|0|1976|Nautor Swan 41
3089|1977|9999|Nautor Swan 411
3090|0|9999|Nautor Swan 42
3091|0|1979|Nautor Swan 43
3091|1980|9999|Nautor Swan 43 Holland
3092|0|1977|Nautor Swan 44
3092|1978|1985|Nautor Swan 441
3092|1986|9999|Nautor Swan 44 Frers
3093|1978|1985|Nautor Swan 441
3093|2000|9999|Nautor Swan 45
3094|0|9999|Nautor Swan 46
3095|0|1986|Nautor Swan 47
3096|0|1979|Nautor Swan 48
3096|1990|9999|Nautor Swan 48 Frers
3097|0|1979|Nautor Swan 48
3097|1990|9999|Nautor Swan 48 Frers
3098|0|9999|Nautor Swan 51
3099|0|1985|Nautor Swan 51
3099|1986|9999|Nautor Swan 53
3101|0|1979|Nautor Swan 55
3101|1988|1995|Nautor Swan 55 Frers
3101|1996|9999|Nautor Swan 56
3102|0|9999|Nautor Swan 57
3103|0|9999|Nautor Swan 59
3104|0|1995|Nautor Swan 61
3104|1996|9999|Nautor Swan 62
3171|1990|9999|Tartan 3500
3256|2000|9999|Tartan 3700
3174|0|1993|Tartan 38
3174|1994|9999|Tartan 3800
3175|0|1983|Tartan 41
3176|0|1988|Tartan 41
3176|1989|1995|Tartan 412
3176|1996|9999|Tartan 4100
3179|0|9999|Tartan 4400
3180|0|1989|Tartan 46
3180|1990|9999|Tartan 4600
3051|0|9999|Little Harbor 44
3053|0|9999|Little Harbor 51
2923|0|1999|Gozzard 37A
2923|2000|9999|Gozzard 37A (2000 on)
3121|0|9999|Passport 470
3122|0|9999|Passport Vista 515 Center Cockpit
137|0|1999|Ta Shing 58
137|2000|9999|Ta Shing 58 (2000 on)
103|0|1999|Ta Shing 58
103|2000|9999|Ta Shing 58 (2000 on)
2808|0|9999|Baltic 47
2810|0|9999|Baltic 51
2813|0|9999|Baltic 55
'

say "split the groups by build years (copies of a group for its later models)"
TARGETS=$(mktemp)
prev=""
while IFS='|' read -r id y0 y1 name; do
  [ -n "$id" ] || continue
  if [ "$id" != "$prev" ]; then
    got=$(psql "$DATABASE_URL" -X -qAt -v ON_ERROR_STOP=1 -c "
      UPDATE ref.design_cluster SET year_min = $y0, year_max = $y1 WHERE cluster_id = $id AND status = 'new'
         AND NOT EXISTS (SELECT 1 FROM ref.design_cluster o, ref.design_cluster me WHERE me.cluster_id = $id AND o.cluster_id <> $id
                          AND o.builder = me.builder AND o.length_ft = me.length_ft AND o.year_min = $y0)
      RETURNING cluster_id")
    [ -n "$got" ] && echo "$got|$name" >> "$TARGETS" || echo "  $id ($name): not waiting any more or its years clash, left as it is"
  else
    got=$(psql "$DATABASE_URL" -X -qAt -v ON_ERROR_STOP=1 -c "
      INSERT INTO ref.design_cluster (builder, length_ft, year_min, year_max, boats, median_len, median_beam, year_from, year_to, examples, source, status)
      SELECT builder, length_ft, $y0, $y1, boats, median_len, median_beam, year_from, year_to, examples, source || ' (split by years, Dec 29 2026)', 'new'
        FROM ref.design_cluster WHERE cluster_id = $id
      ON CONFLICT (builder, length_ft, year_min) DO NOTHING RETURNING cluster_id")
    [ -n "$got" ] && echo "$got|$name" >> "$TARGETS" || echo "  copy of $id for $name: already there, left as it is"
  fi
  prev=$id
done <<< "$PLAN"

PORT=3098
cargo build -q --release --manifest-path code/Cargo.toml -p console
code/target/release/console --addr 127.0.0.1:$PORT > /dev/null 2>&1 &
CONSOLE=$!; trap 'kill $CONSOLE 2>/dev/null || true; rm -f "$TARGETS"' EXIT
for i in $(seq 1 30); do curl -s -o /dev/null 127.0.0.1:$PORT/ && break; sleep 1; done
post() { curl -s -o /dev/null -w '%{http_code}' -X POST -H 'HX-Request: true' "127.0.0.1:$PORT/catalog/$1/$2" --data-urlencode "name=${3:-}"; }

say "name each group as its sail class (the console's catalog action)"
while IFS='|' read -r id name; do echo "  $name (group $id): $(post "$id" sail "$name")"; done < "$TARGETS"

say "registry fleet: the boats join their classes"
C uscg fleet --commit | grep -E '^snapshot'
psql "$DATABASE_URL" -X -At -F' | ' -c "
SELECT d.label, count(r.*) AS boats FROM core.entity d
  LEFT JOIN core.relationship r ON r.to_entity = d.entity_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status = 'accepted'
 WHERE d.entity_type = 'design' AND d.merged_into IS NULL
   AND d.label IN (SELECT DISTINCT model_name FROM ref.design_cluster WHERE decided_at > now() - interval '1 hour')
 GROUP BY 1 ORDER BY 1"
say "DONE"
