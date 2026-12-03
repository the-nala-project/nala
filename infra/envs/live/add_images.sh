#!/bin/bash
# Add a folder of pictures to a class's pages (BJ, Nov 30 2026). The pictures go into the database (migration 45), so no release.
#   infra/envs/live/add_images.sh <folder> "<class name>"          -> staging (nala_stage)
#   LIVE=1 infra/envs/live/add_images.sh <folder> "<class name>"   -> live
# Rules:
#   - a file with "header" in its name (BJ Dec 2 2026: e.g. morris_m42_header.png) is the HEADER picture at the top of the class's
#     pages; failing that, a file with "line" in its name (a line drawing, BJ's first rule). The rest are the gallery.
#   - every picture needs a credit: <folder>/credits.csv  (file,license,author,source,page_url,caption)
#     license is one of: Own work, Used with permission, Public domain, CC0, CC BY 4.0, CC BY-SA 4.0 ...
#     Pictures with no credit row are left out; the script adds blank rows for them to credits.csv for BJ to fill in.
#   - running it again updates credits, captions and order (a picture is recognized by its contents, not its name).
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ "${LIVE:-0}" != 1 ] || mutate_guard "$@"   # SOP: backup before and after
DIR=${1:?usage: add_images.sh <folder> "<class name>"}; CLASS=${2:?usage: add_images.sh <folder> "<class name>"}
[ -d "$DIR" ] || die "no folder $DIR"
DB=$(admin_url "$([ "${LIVE:-0}" = 1 ] && echo nala || echo nala_stage)")
[ "$(psql "$DB" -X -qAt -c "SELECT to_regclass('bronze.image_file') IS NOT NULL")" = t ] || die "migration 45 is not on this database yet"
DID=$(psql "$DB" -X -qAt -v c="$CLASS" <<'SQL'
SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND merged_into IS NULL AND lower(label) = lower(:'c') LIMIT 1
SQL
)
[ -n "$DID" ] || die "no class named '$CLASS' (use the name shown on the site, e.g. 'Hinckley Bermuda 40')"
say "adding $(ls "$DIR" | grep -ciE '\.(png|jpe?g|webp)$') pictures from $DIR to $CLASS ($([ "${LIVE:-0}" = 1 ] && echo LIVE || echo staging))"
python3 -I - "$DIR" "$DID" "$CLASS" <<'PY' | psql "$DB" -X -q -v ON_ERROR_STOP=1
import csv, hashlib, base64, os, sys, subprocess
d, did, cls = sys.argv[1:4]
cred_path = os.path.join(d, 'credits.csv')
cred = {}
if os.path.exists(cred_path):
    for r in csv.DictReader(open(cred_path, newline='')):
        if (r.get('file') or '').strip(): cred[r['file'].strip()] = {k: (v or '').strip() for k, v in r.items()}
files = sorted(f for f in os.listdir(d) if f.lower().rsplit('.', 1)[-1] in ('png', 'jpg', 'jpeg', 'webp'))
missing = [f for f in files if not cred.get(f, {}).get('license')]
if missing:
    new = not os.path.exists(cred_path)
    with open(cred_path, 'a', newline='') as fh:
        w = csv.writer(fh)
        if new: w.writerow(['file', 'license', 'author', 'source', 'page_url', 'caption'])
        for f in missing:
            if f not in cred: w.writerow([f, '', '', '', '', ''])
    print(f"\\echo 'left out (no credit yet; fill in {cred_path}): {', '.join(missing)}'")
q = lambda s: "NULL" if s in (None, '') else "'" + s.replace("'", "''") + "'"
mime = {'png': 'image/png', 'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'webp': 'image/webp'}
headers = [f for f in files if 'header' in f.lower() and f not in missing] or [f for f in files if 'line' in f.lower() and f not in missing]
if len(headers) > 1: print(f"\\echo 'more than one header picture; header = {headers[0]}'")
print("BEGIN;")
if headers:  # one header per class: the old one moves to the gallery
    print(f"UPDATE bronze.image SET role = 'gallery' WHERE design_id = '{did}' AND role = 'header';")
for n, f in enumerate(files):
    if f in missing: continue
    c = cred[f]; b = open(os.path.join(d, f), 'rb').read(); sha = hashlib.sha256(b).hexdigest()
    role = 'header' if headers and f == headers[0] else 'gallery'
    kind = 'line_drawing' if 'line' in f.lower() else 'photo'
    wh = subprocess.run(['sips', '-g', 'pixelWidth', '-g', 'pixelHeight', os.path.join(d, f)], capture_output=True, text=True).stdout.split()
    w, h = (wh[-3], wh[-1]) if len(wh) >= 4 else ('NULL', 'NULL')
    src = c.get('source') or ('BJ' if c['license'].lower().startswith('own') else 'contributed')
    credit = ' / '.join(x for x in (c.get('author'), c['license']) if x)
    print(f"""WITH i AS (
  INSERT INTO bronze.image (sha256, depicts, kind, subject, design_id, source, title, page_url, local_path, mime, width, height,
                            license, author, credit, status, decided_by, decided_at, role, sort, caption)
  VALUES ('{sha}', 'sistership', '{kind}', {q(cls)}, '{did}', {q(src)}, {q(f)}, {q(c.get('page_url'))}, {q('db:' + f)},
          '{mime[f.lower().rsplit('.', 1)[-1]]}', {w}, {h}, {q(c['license'])}, {q(c.get('author'))}, {q(credit)},
          'accepted', 'curator:bj', now(), '{role}', {0 if role == 'header' else 10 + n}, {q(c.get('caption'))})
  ON CONFLICT (sha256) DO UPDATE SET design_id = EXCLUDED.design_id, kind = EXCLUDED.kind, page_url = EXCLUDED.page_url,
     license = EXCLUDED.license, author = EXCLUDED.author, credit = EXCLUDED.credit, source = EXCLUDED.source, status = 'accepted',
     role = EXCLUDED.role, sort = EXCLUDED.sort, caption = EXCLUDED.caption
  RETURNING image_id)
INSERT INTO bronze.image_file (image_id, bytes) SELECT image_id, decode('{base64.b64encode(b).decode()}', 'base64') FROM i
ON CONFLICT (image_id) DO NOTHING;
\\echo '{role:7} {f.replace("'", "")}'""")
print("COMMIT;")
PY
psql "$DB" -X -qAt -F' | ' -c "SELECT role, sort, title, license FROM bronze.image WHERE design_id = '$DID' AND status = 'accepted' ORDER BY sort"
