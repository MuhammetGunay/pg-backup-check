# pg-backup-check

A read-only script that checks PostgreSQL WAL archiving and backup settings on a Linux server. It finds running servers on its own and tells you what would stop you from recovering.

It changes no settings, writes no files and sends nothing over the network.

## Run it

```bash
curl -fsSLO https://raw.githubusercontent.com/MuhammetGunay/pg-backup-check/main/pg-backup-check.sh
less pg-backup-check.sh
sudo bash pg-backup-check.sh
```

Example from a server where archiving is broken:

```text
PostgreSQL on port 5432 (/var/lib/postgresql/16/main)
  [ OK ] wal_level is replica
  [ OK ] archive_mode is on
  [ OK ] archive_command is set
  [FAIL] the last archive attempt failed: new WAL is not being saved
  [WARN] archiving has failed 6 time(s) since statistics were reset
  [FAIL] 13 WAL files are waiting to be archived
  [ OK ] data checksums are on
```

## What it checks

| Check | Why it matters |
|---|---|
| `wal_level` | `minimal` makes point-in-time recovery impossible |
| `archive_mode`, `archive_command`, `archive_library` | Finds archiving that is off, empty, or set to something like `/bin/true` |
| `pg_stat_archiver` | Shows if the last archive attempt failed |
| Waiting WAL files | Archiving that falls behind can fill the disk |
| Data checksums | Without them, disk corruption is harder to notice |

Exit codes: `0` no problems, `1` problems found, `2` something could not be checked. You can use it in cron or monitoring.

## What it cannot tell you

- **If your backup restores.** Only a restore can show that.
- **If your archive has gaps.** It reads the server, not the backup repository.
- **A failure that has only just started with asynchronous archiving** (for example `archive-async` in pgBackRest). The counters can still look healthy right after the storage goes down. Run the check regularly.

## Requirements

Linux, Bash, root access and PostgreSQL 12 or newer. Tested with PostgreSQL 16. It does not work for managed databases such as RDS or Cloud SQL.

## Automatic restore tests

I also sell [pgsafe](https://pgsafe.netlify.app), a $29 kit that sets up pgBackRest, restores your latest backup every week and alerts you if it fails. This script is free and works without it.

## License

MIT
