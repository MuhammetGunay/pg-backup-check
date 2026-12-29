# pgsafe errors and what to do

[pgsafe guide](README.md) / errors

[pgsafe](https://pgsafe.netlify.app) by Geribase checks that your PostgreSQL backups restore. When something is wrong it says so in one sentence, with a number such as `PGS-1012`. The number stays the same in every version from 1.7.1 on. Using an older version? Search this page for the text of the message.

To see the present state of a server:

```bash
sudo pgsafe status
```

More details are in these logs:

```bash
sudo journalctl -u 'pgsafe-*' --since today
sudo ls -l /var/log/pgbackrest
```

| Numbers | About |
|---|---|
| [1001 to 1022](#server-and-setup) | The server and the setup |
| [2001 to 2010](#backups-and-wal-archiving) | Backups, WAL archiving, disks |
| [3001 to 3008](#restore-test) | The restore test |
| [4001 to 4010](#getting-back-data) | Getting back deleted or changed data |
| [5001 to 5006](#pg_dump-files) | Tests of pg_dump files |

## Server and setup

### PGS-1001
**Not started as root.** Put `sudo` in front of the command.

### PGS-1002
**No running PostgreSQL was found.** pgsafe reads every path from the running server, so start PostgreSQL first. If it doesn't start, look in the PostgreSQL log for the reason. In an alert this means that the server is down now and no new backups are made.

### PGS-1003
**Several PostgreSQL servers run on this machine, or none matches your configuration.** Set `PG_DATA` or `PG_PORT` in `/etc/pgsafe/pgsafe.conf` to choose one. `sudo /opt/pgsafe/bin/pgsafe-doctor.sh` shows what is running.

### PGS-1004
**The configuration is missing or incomplete.** The file is `/etc/pgsafe/pgsafe.conf` and only root can read it. The message names the setting. The easiest way to create a correct file is `sudo bash start.sh`.

### PGS-1005
**python3 is missing.** `sudo apt install -y python3` or `sudo dnf install -y python3`.

### PGS-1006
**PostgreSQL's own programs were not found.** pgsafe needs `pg_ctl` and `psql`, and `initdb` for tests of pg_dump files. Install the PostgreSQL server package, or set `PG_BIN` in the configuration to the directory with these programs.

### PGS-1007
**pgBackRest is missing or older than 2.59.3.** Your distribution often has an old version. Add the repository of the PostgreSQL project ([Debian and Ubuntu](https://www.postgresql.org/download/linux/), [RHEL and others](https://www.postgresql.org/download/linux/redhat/)), then install `pgbackrest`.

### PGS-1008
**This server is a standby.** Run pgsafe on the primary. After a failover, set it up on the new primary.

### PGS-1009
**This PostgreSQL version is not supported.** pgsafe supports versions 12 to 19.

### PGS-1010
**pgsafe can't connect to PostgreSQL.** The server may be starting, stopping or at its connection limit. If it runs, check that the OS user of PostgreSQL may log in over the local socket: `pg_hba.conf` needs a line `local all postgres peer`.

### PGS-1011
**The check before the setup found problems.** Nothing was changed. The lines marked `FAIL` above this message say what to fix.

### PGS-1012
**Another tool already archives WAL on this server.** Two tools can't share that job, so setup stops and changes nothing. If your backups are made with pgBackRest, pgsafe can test them and leave your settings as they are: choose that in `sudo bash start.sh`. For Barman, WAL-G and others, see [Questions](faq.md#i-already-use-barman-or-wal-g-can-i-use-pgsafe).

### PGS-1013
**pgBackRest has no backup under this stanza name.** List the names with `sudo -u postgres pgbackrest info` and set `STANZA` in `/etc/pgsafe/pgsafe.conf`.

### PGS-1014
**The backup storage can't be read with these settings.** Nothing was changed. The rest of the message says why:

| Text | What to do |
|---|---|
| `wrong REPO_CIPHER_PASS` | There are backups with another passphrase. Use the first one. Without it nobody can read them. |
| `TLS problem` | Use the DNS name of the storage, not an IP address. The certificate must contain that name. |
| `403` | The key is wrong or may not use this bucket. |
| `404` | The bucket doesn't exist or the region is wrong. Create the bucket first. |
| `HostConnectError`, `unable to get address` | Check the address and the internet access of the server. |

### PGS-1015
**PostgreSQL didn't start with the new settings, so pgsafe took them back.** PostgreSQL runs again, without WAL archiving. The PostgreSQL log says what was wrong. Often it is another setting that somebody changed earlier and that became active with this restart.

### PGS-1016
**PostgreSQL doesn't start, also without the settings of pgsafe.** Look in the PostgreSQL log now. With systemd: `sudo journalctl -u 'postgresql*' -n 50`.

### PGS-1017
**The PostgreSQL configuration has errors, so pgsafe doesn't restart the server.** It might not start again. The message shows the file and the line. Correct it, then try again.

### PGS-1018
**The certificate file of your storage can't be used.** `S3_CA_FILE` must exist and the `postgres` user must be able to read it. Put it in `/etc/pgbackrest/` with mode 644.

### PGS-1019
**The storage refused the key (403).** The access key or the secret is wrong, or the key has no access to this bucket.

### PGS-1020
**systemd is not running**, for example in a container. Run `pgsafe-setup.sh --no-systemd` and schedule the scripts yourself with cron.

### PGS-1021
**This directory can't be used.** It is a system directory, it belongs to a live database or to the backups, pgsafe didn't make what is in it, or the user of PostgreSQL can't write there. pgsafe stops, deletes and restores only in directories that it made itself, so nothing was changed. Choose an empty directory of its own.

### PGS-1022
**The port for the temporary copy is in use.** Set `RESTORE_TEST_PORT` in the configuration to a free port.

### PGS-1023
**PostgreSQL is running but doesn't answer.** Your applications are probably waiting too. Look at a full or slow disk, at storage that is gone (NFS), at the load (`top`) and at the log of PostgreSQL. pgsafe waits only a short time, sends this alert and tries again at the next run.

## Backups and WAL archiving

### PGS-2001
**A backup failed.** Your older backups are still there. Look at the last lines in `/var/log/pgbackrest`, then run `sudo -u postgres pgbackrest --stanza=main check`. Common reasons are a full disk, a storage that can't be reached and a changed key.

### PGS-2002
**WAL archiving fails.** PostgreSQL can't store its log of changes. You can go back only to the last file that was stored, and `pg_wal` grows until it works again. Run `sudo -u postgres pgbackrest --stanza=main check` and fix what it reports. PostgreSQL then sends the waiting files by itself. **Never delete files from `pg_wal` by hand.**

### PGS-2003
**WAL archiving is switched off.** You can't go back to a moment after the last backup. Run `sudo pgsafe` to finish the setup. If somebody switched it off on purpose, ask why first.

### PGS-2004
**WAL files don't reach the backup storage in time.** There are two messages:

- **A finished WAL file waits for many minutes.** PostgreSQL reports no error, but archiving hangs or is too slow. Check that the storage answers, then do the same as for PGS-2002. The files stay on this server until they are saved, so watch the disk.
- **No WAL file was archived for longer than your limit** (`ARCHIVE_MAX_AGE_MIN`). On a quiet server this can be normal: raise the limit or leave it empty.

### PGS-2005
**pgBackRest couldn't send a WAL file in the background.** The message contains its error. Do the same as for PGS-2002.

### PGS-2006
**Another job of pgsafe is still running.** Wait until it has finished. If this comes every day, the backup or the test takes too long for its schedule.

### PGS-2007
**A disk is almost full.** PostgreSQL stops when it can't write. Free space or enlarge the disk. If `pg_wal` is what grows, look for PGS-2002 or PGS-2008. The limit is `DISK_MAX_PCT`, 90 by default.

### PGS-2008
**A replication slot that nobody uses keeps old WAL files** and can fill the disk. If its standby or client still exists, start it again. If nothing needs the slot, drop it: `select pg_drop_replication_slot('name');`. A standby whose slot was dropped may have to be built again.

### PGS-2009
**WAL files are missing in the backup storage.** A restore stops at the first missing file. Fix archiving (PGS-2002), then take a full backup with `sudo pgsafe`. From that backup on you can go back to any moment again.

### PGS-2010
**`pgbackrest verify` found damaged files or didn't finish.** Take a new full backup and test it. Check the disk or the storage that holds the backups.

### PGS-2011
**PostgreSQL has damaged pages.** The disk or the memory of this server changed data that PostgreSQL had written. pgBackRest found it while it took the backup, and the message names the table or index. The backup was saved, but the damage is in it too.

pgsafe doesn't delete older backups until a new backup has no damage, because an older one may still hold the good pages. This needs more space, so watch the disk.

- **An index:** build it again with `reindex index concurrently <name>`, then take a new backup.
- **A table:** get the rows from an older backup into a temporary copy with `sudo pgsafe`, **Get back data**, and compare. Don't restart the server or delete anything before you have a copy of the good rows.
- Check the disks (`dmesg`, `smartctl`) and the memory. Damage often comes back until the hardware is replaced.

### PGS-2012
**Another server writes into the backup storage of this server.** Usually somebody cloned this server, or restored it on another machine for a test, and the clone still has the same backup settings. The message shows the time of its last file, or the name of a WAL file that is not from this server.

Your live databases are fine, and pgsafe goes on restoring the data of this server only. But the clone fills your storage, and if it makes backups too, they can push out the ones of this server. Do this soon:

1. Find the clone. On the clone, run `sudo pgsafe` and remove pgsafe. If it never had pgsafe, set `archive_mode = off` there and restart its PostgreSQL. **Do this on the clone, never on this server.**
2. If the clone needs backups, give it a storage of its own.
3. Take a full backup of this server. The alert ends 24 hours after the last file of the clone.

**If the message names a WAL file,** the clone was made by copying the disk, and PostgreSQL can't save its own file with this name. First switch off the clone. Then delete the file of the clone in the storage. This finds it:

```
sudo -u postgres pgbackrest --stanza=main repo-ls --recurse archive | grep <name of the WAL file>
```

And this deletes it. Check the name twice, because a deleted file can't be brought back:

```
sudo -u postgres pgbackrest --stanza=main repo-rm "archive/<the line that you found>"
```

PostgreSQL then saves its own file within a minute. Take a full backup, and run a restore test.

If this server is the old one and the other server has taken over its work (failover), it is the other way round: use pgsafe on the new server and switch this one off.

### PGS-2013
**The backup storage does not answer.** Usually the server of a network drive (NFS) is down or can't be reached. Your databases keep running, but new changes are not saved, and there are no backups until the storage is back.

1. Check the network and the server that holds the drive. `df -h` hangs too while the drive doesn't answer.
2. When the drive is back, PostgreSQL saves the waiting files by itself. Run `sudo pgsafe check` after some minutes.
3. Until then the waiting files stay on the disk of this server, so watch its free space.

### PGS-2014
**A backup was stopped before it filled the disk.** The backups are on a disk that your server also needs, and less than 5% (or 5 GB on a large disk) was free. Your older backups are still there, but there is no new one. The unfinished backup may still use space: the next backup continues it or deletes it.

1. See what uses the space: `df -h`.
2. Move the backups to another disk or to S3: `sudo pgsafe`, then **Settings**. Or make room on this disk.
3. Take a backup: `sudo pgsafe`, or `sudo /opt/pgsafe/bin/pgsafe-backup.sh full`.

## Restore test

### PGS-3001
**The restore test stopped with an error.** Don't rely on this backup until a test passes. The reason is in `/var/log/pgbackrest` and in `side.log` in the directory of the temporary copy.

### PGS-3002
**There is not enough space for the temporary copy.** It needs about 1.2 times the size of your databases. On a disk that your server needs, 10% also stays free. Choose a directory on another disk: `sudo pgsafe`, then **Test the newest backup**.

### PGS-3003
**The newest backup is too old.** The nightly backup didn't run or failed. Look for PGS-2001 and check `systemctl list-timers 'pgsafe-*'`. If you back up less often on purpose, raise `RESTORE_TEST_MAX_LAG_HOURS`.

### PGS-3004
**A temporary copy is still open.** Close it with the command in the message, or `sudo pgsafe`, then **Get back deleted or changed data**.

### PGS-3005
**The restored copy didn't finish its recovery.** Look at the last lines of `side.log` in the directory of the copy. A very large amount of WAL can take longer than one hour. Then more frequent full backups help.

### PGS-3006
**The restored copy is not complete.** The replay stopped before the newest WAL file in the archive. The storage was probably unreachable during the test. Check it and run the test again.

### PGS-3007
**Your own check returned something other than `t`.** The backup restores, but `RESTORE_TEST_SQL` says that the data is not what you expect. Run the same query on the live database and compare.

### PGS-3008
**A table in the copy can't be read.** This can be real damage. The message names the table or file. Run the test again with an older backup and check the live database, for example with `pg_amcheck` (PostgreSQL 14 and newer).

### PGS-3009
**The restore test was stopped before it was finished.** Under systemd it may take 6 hours. For a large database, raise the limit with `sudo systemctl edit pgsafe-restore-test.service` (a `[Service]` section with `TimeoutStartSec=12h`), put the copy on a faster disk, or set `RESTORE_TEST_READ=catalog`.

### PGS-3010
**A temporary copy couldn't be stopped or deleted.** Your live databases are not affected, but the copy uses disk space. The usual reason is a disk that hangs or storage that is gone. When the disk works again, run the command from **PGS-3004** or the next restore test: both delete the copy.

### PGS-3011
**An index or a table in the restored copy is damaged.** The message names it. The same damage is probably in the live database, where it can give wrong results without any error. Check there with `pg_amcheck`. A damaged index can be rebuilt with `reindex index concurrently <name>`. If a table is damaged, an older backup may still be good. pgsafe keeps the older backups until a restore test passes again, so after the repair take a backup and run the test.

### PGS-3012
**The temporary copy was closed before it filled the disk.** Your live database is not affected. A copy can grow larger than the backup, because all changes since the backup are added to it. Choose a directory on another disk: `sudo pgsafe`, then **Test the newest backup** or **Get back deleted or changed data**. A new full backup also helps, because fewer changes have to be added.

## Getting back data

### PGS-4001
**The date or the time isn't clear.** Use the clock of the server and the form `2026-12-25 14:05`. The scripts also need the time zone, for example `2026-12-25 14:05:00+03`. A moment in the future isn't possible.

### PGS-4002
**That moment is before your oldest backup.** The message shows the oldest moment you can go to. If you have an older pg_dump file, `sudo pgsafe` can check it.

### PGS-4003
**WAL files are missing for that moment.** Choose the moment before or after the hole that the message shows. See also PGS-2009.

### PGS-4004
**There is no backup to start from, or the list can't be read.** Check that the storage can be reached: `sudo pgsafe`, then **Full status**. Without a backup, WAL files alone don't help.

### PGS-4005
**The archive ends before that moment.** The newest changes may not be archived yet. Choose an earlier time, or check archiving (PGS-2002).

### PGS-4006
**The copy couldn't be opened.** Your live databases were not changed. The reason is in `side.log` in the directory of the copy.

### PGS-4007
**pgsafe can't write back rows of this table safely.** It has no primary key, its columns have changed, or it is split into partitions. For a partitioned table, choose the partition. In the other cases pgsafe saves the old table as a CSV file and writes nothing.

### PGS-4008
**These rows point to rows in another table that are gone too.** Nothing was written. Get back the other table first, then this one.

### PGS-4009
**Somebody changed one of these rows in the meantime.** Nothing was written. Compare the table again and decide with the present values.

### PGS-4010
**Another session holds a lock on the table.** Nothing was written. Try again when it has finished.

## pg_dump files

### PGS-5001
**This is not a pg_dump file, or it can't be read.** pgsafe reads plain SQL, `.sql.gz`, custom, tar and directory formats. On a network drive, check that root may read the file.

### PGS-5002
**The file is cut off or damaged.** It can't restore everything. Use an older file and make a new dump now. Often the disk was full or the connection broke while the dump was written.

### PGS-5003
**The file loads with errors.** The message shows the first ones. `is not available` means that an extension is missing on this server: install it and test again.

### PGS-5004
**There is not enough space for the test.** Choose a directory on another disk.

### PGS-5005
**The file contains no tables.** Check which database the dump job uses.

### PGS-5006
**The temporary server didn't start.** The lines above the message show the reason. Try another directory with more free space.

## Still stuck?

Customers: reply to your order email with the number and the message. Everybody else: [open an issue](https://github.com/MuhammetGunay/pg-backup-check/issues). Don't send your configuration file, passphrase or keys.
