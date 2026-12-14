# Sourced by lib.sh. BJ's SOP (Dec 3 2026, mandatory): every change to live goes through mutate.sh, which takes the backup BJ's rule of Dec 14 2026 asks for.
# A run is "guarded" only while mutate.sh is the parent run that is still alive.
guarded() {
  local id="${NALA_BACKUP_RUN:-}" p=$$
  [[ "$id" =~ ^[0-9]+$ ]] && [ -f "$BK/.mutation_$id" ] || return 1
  while [ "${p:-0}" -gt 1 ]; do [ "$p" = "$id" ] && return 0; p=$(ps -o ppid= -p "$p" | tr -d ' '); done
  return 1
}
# Put in a script that changes live:  mutate_guard "$@"   It starts the script again inside mutate.sh.
mutate_guard() { guarded || exec "$HERE/mutate.sh" bash "$HERE/$(basename "$0")" "$@"; }
