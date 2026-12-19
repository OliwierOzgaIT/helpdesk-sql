# Helpdesk SQL

A small PostgreSQL database for an IT helpdesk, with test data and the queries a team lead would actually run: what is waiting, what is past the SLA, who has too much work, which problems keep coming back.

Everything runs in Docker. The tables and about 400 test tickets from the last 60 days are created automatically the first time the database starts.

## Tables

| Table | What is in it |
|---|---|
| `employees` | 30 people from 5 departments who send tickets |
| `technicians` | 5 technicians, first or second line |
| `sla` | Hours allowed to close a ticket: high 8, medium 24, low 72 |
| `tickets` | Who sent it, who took it, category, priority, status, when it was opened and closed |

The schema is in `sql/01_schema.sql` and the test data in `sql/02_seed.sql`. Ticket dates are generated relative to the current date, so the data always looks recent.

## The queries

All of them are in `queries.sql`:

1. Open and in-progress tickets, most urgent and oldest first
2. Open tickets nobody has taken
3. Open tickets already past their SLA
4. Percent of tickets closed within the SLA, by priority
5. Average and median time to close, by category
6. Open and recently closed tickets per technician
7. Which department sends the most tickets, and about what
8. New tickets per day for the last 14 days, including days with zero
9. The same person with the same problem again within 7 days
10. A `morning_report` view with the numbers for the daily stand-up

Example output of the morning report:

```
 priority | not_closed | unassigned | past_sla
----------+------------+------------+----------
 medium   |         16 |          4 |       13
 high     |          5 |          0 |        4
 low      |          7 |          3 |        3
```

## Run it

You need Docker with the Compose plugin.

```bash
git clone https://github.com/OliwierOzgaIT/helpdesk-sql.git
cd helpdesk-sql
```

Make a `.env` file with a random database password. The command does not print the password. In Git Bash or on Linux:

```bash
printf 'POSTGRES_USER=helpdesk\nPOSTGRES_PASSWORD=%s\n' "$(openssl rand -hex 16)" > .env
```

In PowerShell:

```powershell
$b = New-Object byte[] 16; [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($b)
"POSTGRES_USER=helpdesk", ("POSTGRES_PASSWORD=" + (($b | ForEach-Object { $_.ToString('x2') }) -join '')) | Set-Content .env -Encoding ascii
```

The password is saved in the database when the database is created. If you make a new `.env` later, start again with `docker compose down -v`.

Start the database:

```bash
docker compose up -d --wait
```

Open a SQL shell in the container:

```bash
docker compose exec db psql -U helpdesk -d helpdesk
```

Or run the whole file at once. In Bash:

```bash
docker compose exec -T db psql -U helpdesk -d helpdesk < queries.sql
```

In PowerShell:

```powershell
Get-Content queries.sql -Raw | docker compose exec -T db psql -U helpdesk -d helpdesk
```

You can also connect with DBeaver or pgAdmin to `127.0.0.1`, port 5432, with the user and password from `.env`. The port is open only on this computer, not to other devices on the network.

To start again with fresh data: `docker compose down -v` and `docker compose up -d --wait`. The init scripts only run when the data volume is empty.

Times are stored in UTC, because that is the default time zone in the Postgres container.

## Security choices

This is a home lab, not a certified or audited system. I used CIS Controls v8.1, NIST CSF 2.0 and ISO/IEC 27001:2022 (Annex A) as a checklist, starting with basic cyber hygiene (CIS IG1). In NIST terms this lab is about Protect.

| What I did | Why this way | Based on |
|---|---|---|
| The database port is published only on `127.0.0.1` | With `5432:5432` Docker opens the port on every network card of the computer, so other devices on the same network could try passwords against the database | CIS 12.2, NIST PR.IR-01, ISO A.8.22 |
| `.env` is made by a command that picks a random 32 character password and does not print it. `.env` is in `.gitignore`, and `.env.example` has no password in it | With a password copied from an example file, every copy of the lab would have the same password, and anyone who read the repo would know it | CIS 5.2, NIST PR.AA-01, ISO A.5.17 |
| There is no `postgres` account. The only database account is `helpdesk`, with the random password | Password guessing tools try `postgres` first, because it exists in almost every install | CIS 4.7, NIST PR.PS-01, ISO A.8.9 |
| Failed logins show up in `docker compose logs db` as `password authentication failed` | Without a log line nobody would notice someone guessing passwords | CIS 8.2, NIST PR.PS-04, ISO A.8.15 |
| The official `postgres:16.16-alpine` image with the full version number. PostgreSQL 16 gets fixes until November 2028 | With `latest`, a pull could bring a new major version that cannot open the old data volume. I stayed on 16 because moving to 18 needs a dump and restore of the data | CIS 2.2, NIST PR.PS-02, ISO A.8.8 |

**Not covered here:** backups (the data is generated test data, and `docker compose down -v` with `up` builds it again), a separate read-only account for the reports (everything runs as `helpdesk`, the superuser), TLS for database connections (the port is only on `127.0.0.1`, so the traffic does not leave this computer).

## Problems I ran into

- **All 400 tickets got the same date.** I generated the date in a `LATERAL` subquery with `random()`. Postgres saw that the subquery did not depend on the outer row and ran it only once. Adding a reference to the row number (`+ n * interval '0'`) made it run for every row. I only noticed because the first "open tickets" list was empty: every ticket had the same old date, so all of them were already closed.
- **The "problem came back" query returned 86 rows.** I first matched the same person and the same category. With 6 categories, almost everyone had two network or account tickets in a week. Matching the exact problem left 30 rows, which is a list someone can actually go through.
- **The average time to close looked bad.** A few tickets that took 3 or 4 days pulled the average up to about 25 hours, while the median was between 15 and 21 hours depending on the category. I added the median next to the average.
- **`< queries.sql` does not work in PowerShell.** PowerShell does not have input redirection, so I added the `Get-Content` version to this README.

## What I learned

- `LEFT JOIN` to keep rows with no match, like tickets nobody took or days with no tickets
- `count(*) FILTER (WHERE ...)` to count several things in one pass
- Window functions (`lag`) to compare a row with the previous one for the same person
- Running init scripts in the official Postgres image through `/docker-entrypoint-initdb.d`
- Keeping test data repeatable with `setseed`
