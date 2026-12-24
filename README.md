# pg-backup-check: check PostgreSQL WAL archiving and backup settings

You have PostgreSQL backups. Would they let you recover? This free, read-only script finds the settings and archiving failures that would stop you, on any Linux server and with any backup tool (pgBackRest, Barman, WAL-G or your own `archive_command`).

**Safe on a production server:** it changes no settings, writes no files, restarts nothing and sends nothing over the network. It is one Bash file that you can read before you run it.

## Run it

```bash
curl -fsSLO https://raw.githubusercontent.com/MuhammetGunay/pg-backup-check/main/pg-backup-check.sh
less pg-backup-check.sh
sudo bash pg-backup-check.sh
```

Sample output, put together from several test runs, to show what problems look like:

```text
PostgreSQL on port 5432 (/var/lib/postgresql/16/main)
  [ OK ] wal_level is replica
  [ OK ] archive_mode is on
  [ OK ] archive_command is set
  [FAIL] the last archive attempt failed: new WAL is not being saved
  [WARN] archiving has failed 6 time(s) since statistics were reset
  [FAIL] 13 WAL files are waiting to be archived
  [WARN] the last base backup ended 23 days ago (2026-12-01 03:00:00 UTC)
  [FAIL] replication slot old_standby is not in use and holds back 1819 MB of WAL: it can fill the disk
  [WARN] disk /var is 84% full (6120 MB free)
  [ OK ] data checksums are on
```

## What it checks

| Check | Why it matters |
|---|---|
| `wal_level` | `minimal` makes point-in-time recovery impossible |
| `archive_mode`, `archive_command`, `archive_library` | Finds archiving that is off, empty, set to something like `/bin/true`, or hiding its own errors with `\|\| true` |
| `pg_stat_archiver` | Shows if the last archive attempt failed |
| Waiting WAL files | Archiving that falls behind can fill the disk |
| Last base backup | Without one, archived WAL is useless. Warns after 7 days. It reads the record that PostgreSQL keeps in `pg_wal` while archiving is on |
| Replication slots | A slot that nobody uses keeps WAL until the disk is full |
| Free disk space | PostgreSQL stops when it cannot write WAL. Checks the data and `pg_wal` disks |
| Data checksums | Without them, disk corruption is harder to notice |

Exit codes: `0` no problems, `1` problems found, `2` something could not be checked. You can use it in cron or monitoring.

## What it cannot tell you

- **If your backup restores.** Only a restore can show that.
- **Backups made with `pg_dump` or disk snapshots.** PostgreSQL keeps no record of them.
- **If the last base backup still exists.** It sees when the backup ended, not the files.
- **If your archive has gaps.** It reads the server, not the backup repository.
- **A failure that has only just started with asynchronous archiving** (for example `archive-async` in pgBackRest). The counters can still look healthy right after the storage goes down. Run the check regularly.

## Requirements

Linux, Bash, root access and PostgreSQL 12 or newer. Tested with PostgreSQL 16. It does not work on Windows or for managed databases such as RDS or Cloud SQL.

## Test that your backup restores

This script checks settings. Only a restore proves that a backup works. You can test one yourself:

- [Test a pgBackRest restore without touching production](https://pgsafe.netlify.app/test-pgbackrest-restore/)
- [Recover deleted rows without stopping production](https://pgsafe.netlify.app/recover-deleted-rows-postgresql/)
- [Find a missing WAL file that pgBackRest doesn't report](https://pgsafe.netlify.app/pgbackrest-missing-wal/)

I also sell [pgsafe](https://pgsafe.netlify.app), a $29 kit that does this for you. You start it with one command, and it finds your pgBackRest backups or pg_dump files, restores one into a temporary copy and counts the rows. It can repeat this every week for pgBackRest backups and email you if it fails. [See how it works](https://pgsafe.netlify.app/getting-started/). This script is free and works without it.

## License

MIT
