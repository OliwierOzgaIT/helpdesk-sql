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
cp .env.example .env          # then set a password
docker compose up -d
```

Open a SQL shell in the container:

```bash
docker exec -it helpdesk-db psql -U helpdesk -d helpdesk
```

Or run the whole file at once. In Bash:

```bash
docker exec -i helpdesk-db psql -U helpdesk -d helpdesk < queries.sql
```

In PowerShell:

```powershell
Get-Content queries.sql -Raw | docker exec -i helpdesk-db psql -U helpdesk -d helpdesk
```

You can also connect with DBeaver or pgAdmin to `localhost`, port 5432, with the user and password from `.env`.

To start again with fresh data: `docker compose down -v` and `docker compose up -d`. The init scripts only run when the data volume is empty.

Times are stored in UTC, because that is the default time zone in the Postgres container.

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
