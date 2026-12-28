# pg-backup-check: would your PostgreSQL backups let you recover?

A free, read-only script for anyone who runs PostgreSQL on their own Linux server. Run it once and see, in a few seconds, what would stop you from recovering:

- WAL archiving that is off, failing, or only looks like it works
- no recent base backup
- a replication slot or a full disk that is about to stop the server

It works with any backup tool: pgBackRest, Barman, WAL-G or your own `archive_command`.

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
| `pg_stat_archiver` | Shows if the last archive attempt failed, or if any failed in the last 24 hours |
| Waiting WAL files | Archiving that falls behind can fill the disk |
| Last base backup | Without one, archived WAL is useless. Warns after 7 days. It reads the record that PostgreSQL keeps in `pg_wal` while archiving is on |
| Replication slots | A slot that nobody uses keeps WAL until the disk is full |
| Free disk space | PostgreSQL stops when it cannot write WAL. Checks the data and `pg_wal` disks |
| Data checksums | Without them, disk corruption is harder to notice |
| A server that hangs | If PostgreSQL runs but gives no answer within 10 seconds, that is reported as a problem |
| On a standby | Connection to the primary, how far it is behind, and disk space. Run the script on the primary too |

Exit codes: `0` no problems, `1` problems found, `2` something could not be checked.

## Change the limits

| Option | Meaning | Default |
|---|---|---|
| `--backup-days N` | Warn when the last base backup is older than N days | 7 |
| `--slot-mb N` | Limit for the WAL that a replication slot holds back, in MB | 1024 |
| `--disk-pct N` | A disk this full is a problem, 10 points below is a warning | 90 |
| `--lag-min N` | Warn when a standby is more than N minutes behind | 15 |

## Use it with your monitoring

**Checkmk:** save this as `/usr/lib/check_mk_agent/local/3600/pg_backup` and make it executable. The directory `3600` runs it once an hour. You get one service for each PostgreSQL server.

```bash
#!/bin/bash
exec bash /usr/local/bin/pg-backup-check.sh --checkmk
```

```text
0 "PostgreSQL backup 5432" - 8 checks passed
2 "PostgreSQL backup 5433" - FAIL the last archive attempt failed: new WAL is not being saved
```

**Nagios, Icinga and others:** `pg-backup-check.sh --nagios` prints one line and exits with `0` ok, `1` warning, `2` critical or `3` unknown. It needs root, so allow it with `sudo` for the monitoring user.

In both modes, data checksums that are off are not reported.

## What it cannot tell you

- **If your backup restores.** Only a restore can show that.
- **Backups made with `pg_dump` or disk snapshots.** PostgreSQL keeps no record of them.
- **If the last base backup still exists.** It sees when the backup ended, not the files.
- **If your archive has gaps.** It reads the server, not the backup repository.
- **A failure that has only just started with asynchronous archiving** (for example `archive-async` in pgBackRest). The counters can still look healthy right after the storage goes down. Run the check regularly.

## Requirements

Linux, Bash, root access and PostgreSQL 12 or newer. Version 1.2.0 was tested on Ubuntu 24.04 with every PostgreSQL version from 12 to 19. It does not work on Windows or for managed databases such as RDS or Cloud SQL.

## Next step: test that your backup restores

This script checks the server. Only a restore proves that a backup works. You can do that yourself with these free guides:

- [Test a pgBackRest restore without touching production](https://pgsafe.netlify.app/test-pgbackrest-restore/)
- [Recover deleted rows without stopping production](https://pgsafe.netlify.app/recover-deleted-rows-postgresql/)
- [Find a missing WAL file that pgBackRest doesn't report](https://pgsafe.netlify.app/pgbackrest-missing-wal/)
- [What to do when `pgbackrest verify` takes too long, and why it can hide a damaged backup](https://pgsafe.netlify.app/pgbackrest-verify-slow/)

Or let [pgsafe](https://pgsafe.netlify.app), my paid kit ($29, one payment), do it for you:

| | pg-backup-check (this script, free) | pgsafe ($29) |
|---|---|---|
| Checks WAL archiving, replication slots and disk space | When you run it | Every hour, and it can email you if something is wrong |
| Sets up pgBackRest backups | No | Yes, it asks you a few questions |
| Restores a backup into a temporary copy and counts the rows | No | Yes, every week or every day for pgBackRest, on request for `pg_dump` files |
| Finds missing WAL files in a pgBackRest repository | No | Yes |
| Gets back deleted or changed rows, only the ones you choose | No | Yes |

[Watch the 3-minute demo](https://pgsafe.netlify.app/#demo): how it works, the installation, and deleted rows coming back. The [pgsafe guide](docs/README.md) shows how to install and use it, and explains [every error message](docs/errors.md). You don't need pgsafe to use this script.

## Questions and problems

Found a wrong result, or something that is not clear? [Open an issue](https://github.com/MuhammetGunay/pg-backup-check/issues) with the output of the script. Remove server names and paths first if they are private.

## License

MIT
