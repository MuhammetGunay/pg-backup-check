# pgsafe guide

**pgsafe by Geribase** sets up PostgreSQL backups with pgBackRest, tests that they restore, and gets back deleted or changed rows while your database keeps running. It is a set of Bash scripts with a menu that runs on your own Linux server.

| Page | Answers |
|---|---|
| [Install and set up](getting-started.md) | How do I install pgsafe? What does it ask? What does it change? |
| [Get back deleted or changed data](get-back-data.md) | Someone ran the wrong `DELETE`, `UPDATE` or `DROP TABLE`. What now? |
| [Errors](errors.md) | What does this message or number (`PGS-1012`) mean, and how do I fix it? |
| [Questions](faq.md) | Versions, existing backups, standbys, Patroni, moving, updates, removal |

## The three commands

| Command | When |
|---|---|
| `sudo bash start.sh` | The first time, or to update, inside the unpacked `pgsafe` directory |
| `sudo pgsafe` | Any time later: opens the menu |
| `sudo pgsafe status` | Prints the status without the menu |

![The first screen of pgsafe: the state of backups, automatic test and alerts, and a menu](images/home.png)

Choose with the arrow keys and Enter, or type the number. `q` goes back.

## Where to get it

pgsafe is a paid kit: $29, one payment, for all servers of one organization. New versions cost nothing extra.

- Watch the 3-minute demo: [pgsafe.netlify.app/#demo](https://pgsafe.netlify.app/#demo)
- Search an error number: [pgsafe.netlify.app/errors](https://pgsafe.netlify.app/errors/)
- Buy it or ask a question first: [pgsafe.netlify.app](https://pgsafe.netlify.app)
- Already bought it? Download the newest version: [polar.sh/pgsafe/portal](https://polar.sh/pgsafe/portal). Sign in with the email address of your order.
- Want to check your server first? [pg-backup-check](../README.md) in this repository is free and changes nothing.

This guide describes version 1.6.0 and newer. Two other tools have a similar name, an npm package for migrations and an MCP server. They have nothing to do with this one.
