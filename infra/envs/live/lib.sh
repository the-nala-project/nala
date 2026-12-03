# Shared by the live scripts. Loads .env.live (creating it the first time) and the Terraform outputs.
export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:/opt/homebrew/opt/libpq/bin:/usr/local/bin:$PATH"   # sqlx, cargo, psql, az
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); ROOT=$(cd "$HERE/../../.." && pwd)
ENVF="$ROOT/.env.live"; BK="$HOME/nala-backups"; mkdir -p "$BK"
# complete backups go on the big volume (BJ Dec 3 2026); not plugged in: on the Mac, as before. Logs and the guard's marker stay in $BK.
BKW="$BK"; if mount | grep -q ' on /Volumes/yachtpedigree (' && mkdir -p -m 700 /Volumes/yachtpedigree/nala-backups 2>/dev/null; then BKW=/Volumes/yachtpedigree/nala-backups; fi
say() { echo; echo "=== $(date +%H:%M:%S) $*"; }
die() { echo; echo "STOP: $*"; exit 1; }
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
admin_url() {   # live opens READ-ONLY unless mutate.sh is running (SOP: backup before and after every change); staging is writable
  local ro=""; [ "${1:-nala}" = nala_stage ] || guarded || ro="&options=-c%20default_transaction_read_only%3Don"
  echo "postgres://nalaadmin:${DB_ADMIN_PASSWORD}@$(out db_host):5432/${1:-nala}?sslmode=require&connect_timeout=15$ro"; }
allow_my_ip() { :; }   # no-op: the database firewall is open to all addresses (TLS + passwords)
