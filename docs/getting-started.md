# Install and set up pgsafe

[pgsafe guide](README.md) / install

You need:

- Linux with systemd and root access
- a running PostgreSQL server, version 12 to 19, that is the primary and not a standby
- pgBackRest 2.59.3 or newer, for automatic backups. Tests of pg_dump files work without it

Try it on a test server first.

## 1. Install pgBackRest

Use the repository of the PostgreSQL project, because the version in your distribution is often too old.

Debian and Ubuntu:

```bash
sudo apt install -y postgresql-common
sudo /usr/share/postgresql-common/pgdg/apt.postgresql.org.sh
sudo apt install -y pgbackrest unzip
```

RHEL, Oracle Linux, Rocky and Alma, with the [PostgreSQL repository](https://www.postgresql.org/download/linux/redhat/) already set up:

```bash
sudo dnf install -y pgbackrest unzip python3
```

Check the version. It must be 2.59.3 or higher:

```bash
pgbackrest version
```

## 2. Start pgsafe

Copy the ZIP file to the server, then run:

```bash
unzip pgsafe-v*.zip
cd pgsafe
sudo bash start.sh
```

pgsafe looks at the server first. It changes nothing before you say yes.

| It finds | It offers |
|---|---|
| Backups made with pgBackRest | Restores the newest one into a temporary copy and counts the rows. Then it can repeat this every week or every day. Your backup settings stay as they are |
| pg_dump files | Loads the file you choose into a temporary server and counts the rows |
| No backups | Sets up automatic backups, step by step |

## 3. Answer the questions

For new backups there are four steps:

1. **Where should the backups go?** Another disk, a network drive or S3-compatible storage. This server's own disk also works, but then a broken disk takes the backups with it.
2. **Where should the temporary copy go?** pgsafe restores each tested backup there and deletes it afterwards.
3. **How often should it test?** Every week or every day.
4. **Restart PostgreSQL now?** Only if WAL archiving is off, because PostgreSQL can switch it on only with a restart. pgsafe shows the server, its databases and who is connected, and asks twice. You can also restart later yourself.

Then pgsafe takes the first full backup and restores it. At the end you see `PASSED: this backup restores.`

**Save the passphrase.** The backups are encrypted. Without the passphrase nobody can read them, including you. It is in `/etc/pgsafe/pgsafe.conf`; copy it into your password manager.

## 4. Turn on alerts

`sudo pgsafe`, then **Settings**, then **Alerts**. Choose email, Slack, Discord, another webhook, Telegram or healthchecks.io. pgsafe sends a test message. Without alerts, a failure is only visible in the status and in the server log.

## What runs by itself afterwards

| When | What |
|---|---|
| Every hour | Checks WAL archiving, disk space and unused replication slots |
| Monday to Saturday, 02:30 | Differential backup |
| Sunday, 02:30 | Full backup |
| Wednesday 04:00, or every day at 04:00 | Restore test |

## Monitoring and report

These commands only read:

| Command | What you get |
|---|---|
| `sudo pgsafe check` | One line per check: backup age, restore test, WAL archiving, disks, slots. Exit code 0 ok, 1 warning, 2 critical, 3 unknown |
| `sudo pgsafe check --checkmk`, `--nagios` or `--json` | The same in the format of your monitoring |
| `sudo pgsafe report` | The backups and restore tests of this month, how long a restore took and how much work could have been lost. `--html` makes a page |

The times are in the time zone of the server. Backups start up to some minutes later.

## What it changes on your server

The PostgreSQL settings `archive_mode`, `archive_command` and, if it is `minimal`, `wal_level`. Files in `/etc/pgsafe`, `/etc/pgbackrest/conf.d`, `/opt/pgsafe` and `/var/lib/pgsafe`, and four systemd timers. The [full list](https://pgsafe.netlify.app/what-it-changes/) also shows how to remove it.

Something went wrong? Look up the message in [Errors](errors.md).
