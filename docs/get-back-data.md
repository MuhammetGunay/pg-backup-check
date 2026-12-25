# Get back deleted or changed data with pgsafe

[pgsafe guide](README.md) / get back data

Someone ran a `DELETE` or `UPDATE` with the wrong condition, or dropped a table. pgsafe opens a temporary copy of your databases from just before the mistake, compares it with the live table and puts back only the rows you choose. Your live databases keep running, and everything that was written since then stays.

You need a pgsafe or pgBackRest backup from before the mistake, and WAL archiving that worked until then.

```bash
sudo pgsafe
```

Choose **Get back deleted or changed data**.

## Step 1: the moment

pgsafe shows how far you can go back. Choose the day, then type the time just **before** the mistake, for example `14:05` or `14:05:30`. Use the clock of the server, which is on the screen. pgsafe shows the moment and the backup it will use, and you confirm.

## Step 2: the copy

Choose where the temporary copy goes. It needs about 1.2 times the size of your databases, on any disk with enough space.

## Step 3: the table

Choose the database. pgsafe lists the tables that have a different number of rows now.

![A list of tables with the number of rows then and now](images/choose-table.png)

After an `UPDATE` the number of rows is the same, so choose **Another table** and then yours. A dropped table is marked with "the table is gone".

## Step 4: the rows

pgsafe compares the table row by row and shows what is different.

![Deleted rows and changed values of one table, with the choices](images/compare-rows.png)

You can get back the deleted rows, the old values of the changed rows, or both. **Only some of them** lets you type a condition, for example `id in (5, 7)`. **Show me every row first** also saves the rows in a file.

## Before anything is written

pgsafe shows the server, the database, the table and the number of rows now and afterwards. It asks if you want to write this. Then you type the name of the table, for example `public.orders`.

![The page that shows what will be written, before the question](images/check-before-writing.png)

- Everything is written in one transaction, or nothing.
- If somebody changed one of these rows in the meantime, pgsafe stops.
- It checks that each row is back exactly as it was, unless you let the triggers of the table run.
- An undo file is saved first. The command for it is on the screen.
- If you answer no, nothing is written. The rows stay in a file, and pgsafe shows the command that writes them later.

When you are done, choose **Finish and delete the copy**.

## When it can't put rows back

| Situation | What pgsafe does |
|---|---|
| The table has no primary key, or its columns have changed | Saves the old table as a CSV file and writes nothing |
| The rows need rows in another table that are gone too | Writes nothing. Get back the other table first |
| The moment is before the oldest backup | Shows the oldest moment you can go to |
| WAL files are missing for that moment | Shows the last moment before the hole and the first one after it |

The saved files are in `/var/lib/pgsafe/export`. They contain your data, so delete them when you no longer need them.

Doing it without pgsafe? This [free guide](https://pgsafe.netlify.app/recover-deleted-rows-postgresql/) shows the steps with pgBackRest alone.
