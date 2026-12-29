# Questions about pgsafe

[pgsafe guide](README.md) / questions

## Does pgsafe touch my live database?

The setup changes the settings for WAL archiving and may need one restart, after asking twice. Backups read your data. Restore tests run in a separate temporary copy. pgsafe writes to a live table only when you get back rows, and only after you have seen what will be written and typed the name of the table.

## Which versions work?

PostgreSQL 12 to 19 with pgBackRest 2.59.3 or newer, on Linux with systemd. Version 1.8.2 was tested on Ubuntu 24.04 with PostgreSQL 12 to 19 and on Oracle Linux 8 with PostgreSQL 16.

## Does it work with RDS, Cloud SQL or another managed database?

No. pgBackRest needs access to the files of the server.

## I already use pgBackRest. Do I have to change my setup?

No. `sudo bash start.sh` finds your backups, tests the newest one and can repeat this by itself. Your settings stay as they are.

## I only have pg_dump files. Is pgsafe useful?

Yes. It loads a file into a temporary server, counts the rows and finds files that are cut off or damaged: `sudo pgsafe`, then **Check a pg_dump file**. With pg_dump alone you can go back only to the time of the dump. With pgsafe's own backups you can go back to any moment since the oldest backup.

## I already use Barman or WAL-G. Can I use pgsafe?

pgsafe can't test those backups. Only one tool can archive WAL, so pgsafe stops and changes nothing when it finds another one. You can still test pg_dump files.

## Why test a restore if the backup job says it is fine?

A backup job knows that it wrote files. It doesn't know if PostgreSQL can start from them. We damaged a backup on purpose: [`pgbackrest verify`](https://pgsafe.netlify.app/pgbackrest-verify-slow/) printed nothing with its default options, and the restore failed at once.

## How much space and load does a restore test need?

About 1.2 times the size of your databases, for as long as the test runs. It runs with low priority and doesn't start if the space isn't there. With S3 storage, each test downloads your newest backup, so check what your provider charges.

## Can I use it with standbys?

Yes, on the primary. Rows you put back reach the standbys by replication. After a failover, set pgsafe up on the new primary.

## I cloned my server. What about the backups?

The clone still has the backup settings, so it writes into the backup storage of the first server. Remove pgsafe on the clone, or give the clone a storage of its own. From version 1.8.0 on, pgsafe sends an alert when this happens ([PGS-2012](errors.md#pgs-2012)) and restores only the data of its own server.

## Can I connect it to my monitoring?

Yes. `sudo pgsafe check` gives one result with an exit code. It has formats for Checkmk and Nagios, and JSON for other tools.

## Can I use it with Patroni?

It was not tested with Patroni. Don't let pgsafe restart PostgreSQL there: choose to restart later and use Patroni's own command. Patroni also manages the PostgreSQL settings itself, so try it on a test cluster first.

## Can I build the database on another server from a backup?

Yes. You need the same major version of PostgreSQL, access to the backup storage and the passphrase. The steps are in `docs/RESTORE-RUNBOOK.md` in the kit, scenario B.

## Where are my settings and the passphrase?

In `/etc/pgsafe/pgsafe.conf`, which only root can read. Save the passphrase in your password manager as well.

## How do I update?

Download the newest version from [polar.sh/pgsafe/portal](https://polar.sh/pgsafe/portal), unpack it on the server and run `sudo bash start.sh`. Backups and settings are kept.

## How do I remove it?

`sudo pgsafe`, then **Settings**, then **Remove pgsafe**. Your databases and your backups stay. The settings with the passphrase are kept in a file under `/root`.

## Does pgsafe send anything to you?

No. It connects only to your backup storage and to the alert channels you set up. Everything is Bash that you can read.

## I have another question

[Open an issue](https://github.com/MuhammetGunay/pg-backup-check/issues). Leave out server names, passwords and keys. Customers can also reply to their order email.
