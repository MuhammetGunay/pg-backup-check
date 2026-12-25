#!/usr/bin/env bash
# pg-backup-check: read-only check of PostgreSQL backup and WAL archiving settings.
# It changes no settings, writes no files and sends nothing over the network.
# Usage: sudo ./pg-backup-check.sh [options]
#   --backup-days N   warn when the last base backup is older than N days (default 7)
#   --slot-mb N       limit for WAL that a replication slot holds back, in MB (default 1024)
#   --disk-pct N      a disk this full is a problem, 10 points below is a warning (default 90)
#   --lag-min N       warn when a standby is more than N minutes behind (default 15)
#   --nagios          one line for Nagios, Icinga or Zabbix. Exit code 0 = ok, 1 = warning, 2 = critical, 3 = unknown
#   --checkmk         one line per server, for a Checkmk local check
# Exit code without these two: 0 = no problems (warnings allowed), 1 = problems found, 2 = could not check
# License: MIT
set -uo pipefail
export LC_ALL=C

VERSION=1.2.0
BACKUP_DAYS=7; SLOT_MB=1024; DISK_PCT=90; LAG_MIN=15; MODE=text
FAILS=0; WARNS=0; ERRORS=0
SUMMARY=""; N_OK=0   # what --nagios and --checkmk print
# shellcheck disable=SC2059  # the first argument is the format
say()  { [[ "$MODE" != text ]] || printf "$@"; }
note() { SUMMARY+="${SUMMARY:+; }$1"; }
ok()   { say '  [ OK ] %s\n' "$*"; N_OK=$((N_OK+1)); }
warn() { say '  [WARN] %s\n' "$*"; WARNS=$((WARNS+1)); note "WARN $*"; }
bad()  { say '  [FAIL] %s\n' "$*"; FAILS=$((FAILS+1)); note "FAIL $*"; }
err()  { say '  [ ?? ] %s\n' "$*"; ERRORS=$((ERRORS+1)); note "NOT CHECKED $*"; }

while (( $# )); do
  case "$1" in
    -h|--help) sed -n '2,/^# License/p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    --version) echo "pg-backup-check $VERSION"; exit 0 ;;
    --nagios) MODE=nagios ;;
    --checkmk) MODE=checkmk ;;
    --backup-days|--slot-mb|--disk-pct|--lag-min)
      [[ "${2:-}" =~ ^[1-9][0-9]{0,8}$ ]] || { echo "$1 needs a whole number above 0" >&2; exit 2; }
      case "$1" in --backup-days) BACKUP_DAYS=$2 ;; --slot-mb) SLOT_MB=$2 ;; --disk-pct) DISK_PCT=$2 ;; --lag-min) LAG_MIN=$2 ;; esac
      shift ;;
    *) echo "unknown option: $1 (try --help)" >&2; exit 2 ;;
  esac
  shift
done
[[ "$MODE" == nagios ]] && UNKNOWN=3 || UNKNOWN=2
[[ $EUID -eq 0 ]] || { echo "Run as root: sudo $0"; exit "$UNKNOWN"; }

as_user() {
  local u="$1"; shift
  if command -v runuser >/dev/null; then runuser -u "$u" -- "$@"; else sudo -u "$u" -- "$@"; fi
}

# One line per running server: data|bin|port|socket|user (port is empty if postmaster.pid cannot be read)
instances() {
  local pid ppid user comm parent data exe info port sock
  while read -r pid ppid user comm; do
    [[ "$comm" == postgres || "$comm" == postmaster ]] || continue
    parent=$(ps -o comm= -p "$ppid" 2>/dev/null)
    [[ "$parent" == postgres || "$parent" == postmaster ]] && continue
    data=$(readlink "/proc/$pid/cwd"); exe=$(readlink "/proc/$pid/exe")
    if [[ -z "$data" || -z "$exe" ]]; then
      [[ -d "/proc/$pid" ]] && echo "process $pid||||$user"
      continue
    fi
    # Read as the server's own user, so that a link placed there cannot make root read another file
    info=$(cd / && as_user "$user" cat "$data/postmaster.pid" 2>/dev/null </dev/null)
    port=$(sed -n 4p <<<"$info"); sock=$(sed -n 5p <<<"$info")
    [[ "$port" =~ ^[0-9]+$ ]] || port=""
    echo "$data|$(dirname "${exe% (deleted)}")|$port|${sock:-/tmp}|$user"
  done < <(ps -eo pid=,ppid=,user:64=,comm=)
}

# The check_* functions below run inside check_instance and use its q, get and variables.
check_archiving() {
  if get al "select coalesce(max(setting),'') from pg_settings where name='archive_library'" &&
     get ac "select setting from pg_settings where name='archive_command'"; then
    local noop='^[[:space:]]*((/usr)?(/bin/)?(true|:|echo|cd)([[:space:]][^;&|]*)?|exit[[:space:]]+0)[[:space:]]*$'
    local masked='(\|\||;)[[:space:]]*((/usr)?(/bin/)?true|:|exit[[:space:]]+0)[[:space:]]*;?[[:space:]]*$'
    if [[ -n "$al" ]]; then ok "archive_library is set"
    elif [[ -z "$ac" || "$ac" == "(disabled)" ]]; then bad "archive_command is empty: WAL is kept on this server and never archived"
    elif [[ "$ac" =~ $noop ]]; then bad "archive_command always succeeds without saving anything"
    elif [[ "$ac" =~ $masked ]]; then bad "archive_command hides its own errors: WAL that was not saved is counted as archived"
    else ok "archive_command is set"; fi
  fi

  local st failing age failed recent ready
  if get st "select coalesce(last_failed_time > coalesce(last_archived_time,'-infinity'), false),
                    coalesce(extract(epoch from now()-last_archived_time)::bigint, -1), failed_count,
                    coalesce(last_failed_time > now() - interval '1 day', false) from pg_stat_archiver"; then
    IFS='|' read -r failing age failed recent <<<"$st"
    if [[ "$failing" == t ]]; then bad "the last archive attempt failed: new WAL is not being saved"
    elif [[ "$age" == -1 ]]; then warn "no WAL segment archived since statistics were reset"
    else ok "last WAL segment archived $((age/60)) minutes ago"; fi
    [[ "$recent" == f || "$failing" == t ]] || warn "archiving failed in the last 24 hours, but works again ($failed failure(s) since statistics were reset)"
  fi
  if get ready "select count(*) from pg_ls_archive_statusdir() where name like '%.ready'"; then
    if (( ready > 10 )); then bad "$ready WAL files are waiting to be archived"
    else ok "$ready WAL files waiting to be archived"; fi
  fi
}

# PostgreSQL leaves a small .backup file in pg_wal when a base backup ends (pg_basebackup, pgBackRest, Barman, WAL-G).
check_base_backup() {
  local data="$1" mode="$2" f newest="" stop at days
  [[ "$mode" == on || "$mode" == always ]] || return 0   # without archiving PostgreSQL does not keep this record
  for f in "$data"/pg_wal/*.backup; do [[ -f "$f" ]] && newest="$f"; done   # names sort by WAL position
  if [[ -z "$newest" ]]; then
    warn "no record of a base backup in pg_wal. Either there is none, or the record is gone. Check it with your backup tool (pg_dump and disk snapshots are never seen here)"; return
  fi
  stop=$(as_user "$user" sed -n 's/^STOP TIME: //p' "$newest" </dev/null)
  if ! at=$(date -d "$stop" +%s 2>/dev/null) || [[ -z "$stop" ]]; then err "cannot read the time of the last base backup"; return; fi
  days=$(( ($(date +%s) - at) / 86400 ))
  if (( days > BACKUP_DAYS )); then warn "the last base backup ended $days days ago ($stop)"
  else ok "the last base backup ended $days day(s) ago ($stop)"; fi
}

check_slots() {
  local rows name active mb status n=0 held=0
  get rows "select slot_name, active, coalesce(pg_wal_lsn_diff(pg_current_wal_lsn(), restart_lsn)/1048576, 0)::bigint,
                   coalesce(to_jsonb(s)->>'wal_status','') from pg_replication_slots s
                   where restart_lsn is not null or to_jsonb(s)->>'wal_status' = 'lost' order by 1" || return
  while IFS='|' read -r name active mb status; do
    [[ -n "$name" ]] || continue
    n=$((n+1))
    if [[ "$status" == lost ]]; then bad "replication slot $name is lost: its standby or client has to be set up again"
    elif [[ "$active" == f ]] && (( mb >= SLOT_MB )); then bad "replication slot $name is not in use and holds back $mb MB of WAL: it can fill the disk"
    elif [[ "$active" == f ]]; then warn "replication slot $name is not in use (holds back $mb MB of WAL now, and more over time)"
    elif (( mb >= SLOT_MB )); then warn "replication slot $name is $mb MB behind"
    else held=$((held+1)); fi
  done <<<"$rows"
  if (( n == held )); then ok "$n replication slot(s), none holding back much WAL"; fi
}

check_disk() {
  local data="$1" d name use free seen=""
  for d in "$data" "$data/pg_wal"; do
    read -r use free name < <(timeout 10 df -PB1048576 "$d/" 2>/dev/null | awk 'NR==2{sub("%","",$5); print $5, $4, $6}')
    if [[ ! "$use" =~ ^[0-9]+$ ]]; then err "cannot read the free space of $d"; continue; fi
    [[ "$name" != "$seen" ]] || continue
    seen="$name"
    if (( use >= DISK_PCT )); then bad "disk $name is $use% full ($free MB free): PostgreSQL stops when it cannot write WAL"
    elif (( use >= DISK_PCT - 10 )); then warn "disk $name is $use% full ($free MB free)"
    else ok "disk $name is $use% full ($free MB free)"; fi
  done
}

# A standby can't show if backups are made, but it can fall behind or run out of disk like any other server.
check_standby() {
  local st status behind
  ok "this is a standby. Run this check on the primary too: base backups, archiving and slots are checked there"
  get st "select coalesce((select status from pg_stat_wal_receiver limit 1), 'none'),
                 case when pg_last_wal_receive_lsn() = pg_last_wal_replay_lsn() then 0
                      else coalesce(extract(epoch from now() - pg_last_xact_replay_timestamp())::bigint, -1) end" || return
  IFS='|' read -r status behind <<<"$st"
  if [[ "$status" == streaming ]]; then ok "receives WAL from the primary"
  else warn "is not connected to the primary (normal only if it gets its WAL from an archive)"; fi
  if (( behind < 0 )); then warn "cannot tell how far the standby is behind"
  elif (( behind > LAG_MIN * 60 )); then warn "the standby is $((behind/60)) minutes behind"
  else ok "the standby is less than $((behind/60+1)) minute(s) behind"; fi
}

check_instance() {
  local data="$1" bin="$2" port="$3" sock="$4" user="$5" out
  say '\nPostgreSQL on port %s (%s)\n' "${port:-unknown}" "$data"
  [[ -n "$port" ]] || { err "cannot read postmaster.pid as $user: this server was not checked"; return; }
  local psql="$bin/psql"; [[ -x "$psql" ]] || psql=$(command -v psql) || { err "psql not found"; return; }
  # A server that hangs must not hang this check: 10 s to connect, 30 s for a query
  q() { as_user "$user" env PGCONNECT_TIMEOUT=10 PGOPTIONS="-c statement_timeout=30s" timeout --foreground -k 5 45 "$psql" -X -w -At -v ON_ERROR_STOP=1 -h "$sock" -p "$port" -U "$user" -d postgres -c "$1" </dev/null; }
  if ! out=$(cd / && q "select pg_is_in_recovery()" 2>&1); then
    if [[ -z "$out" || "$out" == *"timeout expired"* || "$out" == *"statement timeout"* ]]; then bad "PostgreSQL is running but does not answer"
    else err "cannot connect as $user: ${out%%$'\n'*}"; fi
    return
  fi
  cd / || return

  local wl="" am="" ac="" al="" ck=""
  # get VAR SQL: a query that fails is reported and never counted as OK
  get() {
    local _v _rc=0
    _v=$(q "$2" 2>/dev/null) || _rc=$?
    if (( _rc == 0 )); then printf -v "$1" '%s' "$_v"; return 0; fi
    [[ $_rc != 124 ]] || { err "a query got no answer in 45 seconds"; return 1; }
    _v=$(q "$2" 2>&1); err "query failed: ${_v%%$'\n'*}"; return 1
  }

  if [[ "$out" == t ]]; then check_standby
  else
    if get wl "show wal_level"; then
      if [[ "$wl" == minimal ]]; then bad "wal_level is minimal: point-in-time recovery is not possible"; else ok "wal_level is $wl"; fi
    fi

    if get am "show archive_mode"; then
      if [[ "$am" == off ]]; then
        bad "archive_mode is off: this server does not archive WAL itself (ignore this if you stream WAL with pg_receivewal or Barman)"
      else
        ok "archive_mode is $am"
        check_archiving
      fi
    fi
    check_base_backup "$data" "$am"
    check_slots
  fi
  check_disk "$data"

  get ck "show data_checksums" || return
  if [[ "$ck" == on ]]; then ok "data checksums are on"
  elif [[ "$MODE" == text ]]; then warn "data checksums are off: silent disk corruption is harder to notice"; fi   # not an alarm for monitoring
}

state() { # state <fails> <errors> <warnings>: 0 ok, 1 warning, 2 critical, 3 unknown
  if (( $1 > 0 )); then echo 2; elif (( $2 > 0 )); then echo 3; elif (( $3 > 0 )); then echo 1; else echo 0; fi
}
WORDS=(OK WARNING CRITICAL UNKNOWN)

say 'pg-backup-check %s (read-only)\n' "$VERSION"
list=$(instances); all=""
if [[ -z "$list" ]]; then say '\n'; err "no running PostgreSQL server found on this host"; all="$SUMMARY"
  [[ "$MODE" != checkmk ]] || echo "3 \"PostgreSQL backup\" - $SUMMARY"
else
  while IFS='|' read -r d b p s u; do
    f0=$FAILS; w0=$WARNS; e0=$ERRORS; SUMMARY=""; N_OK=0
    check_instance "$d" "$b" "$p" "$s" "$u"
    SUMMARY="${SUMMARY:-$N_OK checks passed}"; SUMMARY="${SUMMARY//[|\\]//}"   # these two characters have a meaning in both formats
    if [[ "$MODE" == checkmk ]]; then
      echo "$(state $((FAILS-f0)) $((ERRORS-e0)) $((WARNS-w0))) \"PostgreSQL backup ${p:-unknown}\" - $SUMMARY"
    fi
    all+="${all:+ || }port ${p:-unknown}: $SUMMARY"
  done <<<"$list"
fi
[[ "$MODE" != checkmk ]] || exit 0
if [[ "$MODE" == nagios ]]; then
  rc=$(state "$FAILS" "$ERRORS" "$WARNS"); echo "PGBACKUP ${WORDS[$rc]} - ${all// || / // }"; exit "$rc"
fi

cat <<'T'

This script cannot tell you if a backup restores.
Only a restore can. When did you last try one?
T
printf '\nResult: %d problem(s), %d warning(s), %d check(s) not completed\n' "$FAILS" "$WARNS" "$ERRORS"
(( FAILS > 0 )) && exit 1
(( ERRORS > 0 )) && exit 2
exit 0
