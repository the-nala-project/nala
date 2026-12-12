# Shared by the live scripts. Loads .env.live (creating it the first time) and the Terraform outputs.
export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:/opt/homebrew/opt/libpq/bin:/usr/local/bin:$PATH"   # sqlx, cargo, psql, az
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); ROOT=$(cd "$HERE/../../.." && pwd)
ENVF="$ROOT/.env.live"; BK="$HOME/nala-backups"; mkdir -p "$BK"
# complete backups go on the big volume (BJ Dec 3 2026); not plugged in: on the Mac, as before. Logs and the guard's marker stay in $BK.
BKW="$BK"; if mount | grep -q ' on /Volumes/yachtpedigree (' && mkdir -p -m 700 /Volumes/yachtpedigree/nala-backups 2>/dev/null; then BKW=/Volumes/yachtpedigree/nala-backups; fi
say() { echo; echo "=== $(date +%H:%M:%S) $*"; }
die() { echo; echo "STOP: $*"; exit 1; }
# BJ Dec 3 2026: each finished backup is also copied to the Mac. It never overwrites or removes an older copy; every byte is compared.
# No copy (Mac nearly full, drive error): returns 1 with the reason; the backup on the volume is still complete.
second_copy() {   # second_copy <folder>...   (folders in $BKW)
  local f need free t="$BK/.copying_$$"
  [ "$BKW" != "$BK" ] || { echo "second copy: the volume is not plugged in, this backup is on the Mac only"; return 1; }
  # ~/nala-backups is a link to the same drive since Dec 2026: a copy there protects nothing and fills the drive (BJ Dec 12 2026)
  [ "$(df -P "$BK" | awk 'NR==2{print $1}')" != "$(df -P "$BKW" | awk 'NR==2{print $1}')" ] || return 2
  need=$(du -sgc "$@" | awk 'END{print $1}'); free=$(df -g "$BK" | awk 'NR==2{print $4}')
  [ "$free" -ge $((need + 20)) ] || { echo "second copy: only $free GB free on the Mac, $((need + 20)) needed"; return 1; }
  for f in "$@"; do [ ! -e "$BK/$(basename "$f")" ] || { echo "second copy: $(basename "$f") is already on the Mac"; return 1; }; done
  mkdir -m 700 "$t" || return 1
  for f in "$@"; do
    rsync -a "$f" "$t/" && diff -rq "$f" "$t/$(basename "$f")" || { rm -rf "$t"; echo "second copy: $(basename "$f") did not copy exactly"; return 1; }; done
  for f in "$@"; do mv -n "$t/$(basename "$f")" "$BK/" || { echo "second copy: left in $t"; return 1; }; done
  rmdir "$t" && echo "second copy on the Mac: $BK, every byte the same, $(df -g "$BK" | awk 'NR==2{print $4}') GB free"
}
if [ ! -f "$ENVF" ]; then
  ( umask 077; { echo "# Nala live secrets (git-ignored; also copied into each backup). Generated $(date)."
                 echo "SUFFIX=$(openssl rand -hex 3)"
                 echo "DB_ADMIN_PASSWORD=$(openssl rand -hex 20)"
                 echo "DB_APP_PASSWORD=$(openssl rand -hex 20)"; } > "$ENVF" )
fi
set -a; . "$ENVF"; set +a
# added later (scheduled scraper, Nov 30 2026): the loader login's password, generated once like the others
if ! grep -q '^LOADER_PASSWORD=' "$ENVF"; then
  ( umask 077; echo "LOADER_PASSWORD=$(openssl rand -base64 36 | tr -dc 'A-Za-z0-9' | head -c 40)" >> "$ENVF" ); set -a; . "$ENVF"; set +a
fi
out() { (cd "$HERE" && terraform output -raw "$1" 2>/dev/null) || true; }
. "$HERE/guard.sh"
admin_url() {   # live opens READ-ONLY unless mutate.sh is running (SOP: backup after every change); staging is writable
  local ro=""; [ "${1:-nala}" = nala_stage ] || guarded || ro="&options=-c%20default_transaction_read_only%3Don"
  echo "postgres://nalaadmin:${DB_ADMIN_PASSWORD}@$(out db_host):5432/${1:-nala}?sslmode=require&connect_timeout=15$ro"; }
allow_my_ip() { :; }   # no-op: the database firewall is open to all addresses (TLS + passwords)
