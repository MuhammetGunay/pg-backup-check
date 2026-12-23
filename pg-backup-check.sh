#!/usr/bin/env bash
# pg-backup-check: read-only check of PostgreSQL backup and WAL archiving settings.
# It changes no settings, writes no files and sends nothing over the network.
# Usage: sudo ./pg-backup-check.sh
# Exit code: 0 = no problems (warnings allowed), 1 = problems found, 2 = could not check
# License: MIT
set -uo pipefail
export LC_ALL=C

VERSION=1.0.0
FAILS=0; WARNS=0; ERRORS=0
ok()   { printf '  [ OK ] %s\n' "$*"; }
warn() { printf '  [WARN] %s\n' "$*"; WARNS=$((WARNS+1)); }
bad()  { printf '  [FAIL] %s\n' "$*"; FAILS=$((FAILS+1)); }
err()  { printf '  [ ?? ] %s\n' "$*"; ERRORS=$((ERRORS+1)); }

case "${1:-}" in
  -h|--help) sed -n '2,6p' "$0" | sed 's/^# //'; exit 0 ;;
  --version) echo "pg-backup-check $VERSION"; exit 0 ;;
  "") ;;
  *) echo "unknown option: $1 (try --help)" >&2; exit 2 ;;
esac
[[ $EUID -eq 0 ]] || { echo "Run as root: sudo $0" >&2; exit 2; }

as_user() {
  local u="$1"; shift
  if command -v runuser >/dev/null; then runuser -u "$u" -- "$@"; else sudo -u "$u" -- "$@"; fi
}

# One line per running server: data|bin|port|socket|user
instances() {
  local pid ppid user comm parent data exe sock
  while read -r pid ppid user comm; do
    [[ "$comm" == postgres || "$comm" == postmaster ]] || continue
    parent=$(ps -o comm= -p "$ppid" 2>/dev/null)
    [[ "$parent" == postgres || "$parent" == postmaster ]] && continue
    data=$(readlink "/proc/$pid/cwd") && exe=$(readlink "/proc/$pid/exe") || continue
    [[ -r "$data/postmaster.pid" ]] || continue
    sock=$(sed -n 5p "$data/postmaster.pid")
    echo "$data|$(dirname "${exe% (deleted)}")|$(sed -n 4p "$data/postmaster.pid")|${sock:-/tmp}|$user"
  done < <(ps -eo pid=,ppid=,user:64=,comm=)
}

check_instance() {
  local data="$1" bin="$2" port="$3" sock="$4" user="$5" out
  printf '\nPostgreSQL on port %s (%s)\n' "$port" "$data"
  local psql="$bin/psql"; [[ -x "$psql" ]] || psql=$(command -v psql) || { err "psql not found"; return; }
  q() { as_user "$user" "$psql" -X -At -v ON_ERROR_STOP=1 -h "$sock" -p "$port" -U "$user" -d postgres -c "$1" 2>&1 </dev/null; }
  if ! out=$(cd / && q "select pg_is_in_recovery()"); then err "cannot connect as $user: ${out%%$'\n'*}"; return; fi
  if [[ "$out" == t ]]; then warn "this is a standby; run the check on the primary"; return; fi
  cd / || return

  local wl am ac al ck
  wl=$(q "show wal_level"); am=$(q "show archive_mode"); ck=$(q "show data_checksums")
  ac=$(q "select setting from pg_settings where name='archive_command'")
  al=$(q "select coalesce(max(setting),'') from pg_settings where name='archive_library'")

  if [[ "$wl" == minimal ]]; then bad "wal_level is minimal: point-in-time recovery is not possible"; else ok "wal_level is $wl"; fi

  if [[ "$am" == off ]]; then
    bad "archive_mode is off: this server does not archive WAL itself (ignore this if you stream WAL with pg_receivewal or Barman)"
  else
    ok "archive_mode is $am"
    if [[ -n "$al" ]]; then ok "archive_library is set"
    elif [[ -z "$ac" || "$ac" == "(disabled)" ]]; then bad "archive_command is empty: WAL is kept on this server and never archived"
    elif [[ "$ac" =~ ^[[:space:]]*(/usr)?(/bin/)?(true|:|exit\ 0)[[:space:]]*$ ]]; then bad "archive_command always succeeds without saving anything"
    else ok "archive_command is set"; fi

    local st failing age lag ready
    st=$(q "select coalesce(last_failed_time > coalesce(last_archived_time,'-infinity'), false),
                   coalesce(extract(epoch from now()-last_archived_time)::bigint, -1), failed_count from pg_stat_archiver")
    IFS='|' read -r failing age lag <<<"$st"
    if [[ "$failing" == t ]]; then bad "the last archive attempt failed: new WAL is not being saved"
    elif [[ "$age" == -1 ]]; then warn "no WAL segment archived since statistics were reset"
    else ok "last WAL segment archived $((age/60)) minutes ago"; fi
    [[ "$lag" =~ ^[0-9]+$ ]] && (( lag > 0 )) && warn "archiving has failed $lag time(s) since statistics were reset"
    ready=$(q "select count(*) from pg_ls_archive_statusdir() where name like '%.ready'")
    if [[ "$ready" =~ ^[0-9]+$ ]]; then
      if (( ready > 10 )); then bad "$ready WAL files are waiting to be archived"
      else ok "$ready WAL files waiting to be archived"; fi
    fi
  fi

  if [[ "$ck" == on ]]; then ok "data checksums are on"; else warn "data checksums are off: silent disk corruption is harder to notice"; fi
}

echo "pg-backup-check $VERSION (read-only)"
list=$(instances)
if [[ -z "$list" ]]; then echo; err "no running PostgreSQL server found on this host"
else
  while IFS='|' read -r d b p s u; do check_instance "$d" "$b" "$p" "$s" "$u"; done <<<"$list"
fi

cat <<'T'

This script cannot tell you if a backup restores.
Only a restore can. When did you last try one?
T
printf '\nResult: %d problem(s), %d warning(s), %d check(s) not completed\n' "$FAILS" "$WARNS" "$ERRORS"
(( FAILS > 0 )) && exit 1
(( ERRORS > 0 )) && exit 2
exit 0
