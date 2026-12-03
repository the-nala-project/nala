#!/bin/bash
# Add a designer portrait, a builder logo/crest, or a class sail emblem (migration 60). One picture, with its credit.
#   infra/envs/live/add_mark.sh portrait <file> "<designer name>" "<license>" "<author>" "<page url>" ["caption"]
#   infra/envs/live/add_mark.sh logo     <file> "<builder name>"  "<license>" "<author>" "<page url>" ["caption"]
#   infra/envs/live/add_mark.sh emblem   <file> "<class name>"    "<license>" "<author>" "<page url>" ["caption"]
#   LIVE=1 ... -> live. License: Own work, Used with permission, Public domain, CC0, CC BY 4.0, CC BY-SA 4.0 ...
#   A new picture of the same kind replaces the old one on the page (the old one is kept, set aside).
# Portraits: appropriate size, ideally the designer at the helm of one of their own yachts (BJ). Logos and emblems: a clean
# picture of the crest or sail insignia; racing numbers are a boat's, not a class's, so they go in that boat's photos instead.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ "${LIVE:-0}" != 1 ] || mutate_guard "$@"   # SOP: backup before and after
KIND=${1:?usage: see the top of this file}; FILE=${2:?file}; NAME=${3:?name}; LIC=${4:?license}; AUTH=${5:-}; URL=${6:-}; CAP=${7:-}
[ -f "$FILE" ] || die "no file $FILE"
DB=$(admin_url "$([ "${LIVE:-0}" = 1 ] && echo nala || echo nala_stage)")
case "$KIND" in
  portrait|logo) ETYPE=party;  DEPICTS=party ;;
  emblem)        ETYPE=design; DEPICTS=emblem ;;
  *) die "kind is portrait, logo or emblem" ;;
esac
ID=$(psql "$DB" -X -qAt -v n="$NAME" -v t="$ETYPE" <<'SQL'
SELECT entity_id FROM core.entity WHERE entity_type = :'t' AND merged_into IS NULL AND lower(label) = lower(:'n') LIMIT 1
SQL
)
[ -n "$ID" ] || die "no $ETYPE named '$NAME' (use the name exactly as on the site)"
COL=$([ "$ETYPE" = party ] && echo party_id || echo design_id)
python3 -I - "$FILE" "$ID" "$NAME" "$KIND" "$DEPICTS" "$COL" "$LIC" "$AUTH" "$URL" "$CAP" <<'PY' | psql "$DB" -X -q -v ON_ERROR_STOP=1
import sys, hashlib, base64, os, subprocess
f, eid, name, kind, depicts, col, lic, auth, url, cap = sys.argv[1:11]
q = lambda s: "NULL" if not s else "'" + s.replace("'", "''") + "'"
b = open(f, 'rb').read(); sha = hashlib.sha256(b).hexdigest()
ext = f.lower().rsplit('.', 1)[-1]
mime = {'png': 'image/png', 'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'webp': 'image/webp', 'svg': 'image/svg+xml'}.get(ext)
if not mime: sys.exit("png, jpg, webp or svg only")
wh = subprocess.run(['sips', '-g', 'pixelWidth', '-g', 'pixelHeight', f], capture_output=True, text=True).stdout.split()
w, h = (wh[-3], wh[-1]) if len(wh) >= 4 and wh[-1].isdigit() else ('NULL', 'NULL')
credit = ' / '.join(x for x in (auth, lic) if x)
print("BEGIN;")
print(f"""DO $$ BEGIN IF EXISTS (SELECT 1 FROM bronze.image WHERE sha256 = '{sha}' AND NOT (depicts = '{depicts}' AND kind = '{kind}')) THEN
  RAISE EXCEPTION 'this picture is already on file as another kind of picture (a class or designer photo): use a separate file'; END IF; END $$;""")
print(f"UPDATE bronze.image SET role = 'gallery' WHERE {col} = '{eid}' AND depicts = '{depicts}' AND kind = '{kind}' AND role = 'header';")
print(f"""WITH i AS (
  INSERT INTO bronze.image (sha256, depicts, kind, subject, {col}, source, title, page_url, local_path, mime, width, height,
                            license, author, credit, status, decided_by, decided_at, role, sort, caption)
  VALUES ('{sha}', '{depicts}', '{kind}', {q(name)}, '{eid}', {q('BJ' if lic.lower().startswith('own') else 'contributed')}, {q(os.path.basename(f))},
          {q(url)}, {q('db:' + os.path.basename(f))}, '{mime}', {w}, {h}, {q(lic)}, {q(auth)}, {q(credit)}, 'accepted', 'curator:bj', now(), 'header', 0, {q(cap)})
  ON CONFLICT (sha256) DO UPDATE SET status = 'accepted', role = 'header', license = EXCLUDED.license, author = EXCLUDED.author,
     credit = EXCLUDED.credit, page_url = EXCLUDED.page_url, caption = EXCLUDED.caption
  RETURNING image_id)
INSERT INTO bronze.image_file (image_id, bytes) SELECT image_id, decode('{base64.b64encode(b).decode()}', 'base64') FROM i ON CONFLICT (image_id) DO NOTHING;""")
print("COMMIT;")
print(f"\\echo '{kind} added for {name.replace(chr(39), '')}'")
PY
