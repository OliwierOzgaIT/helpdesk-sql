-- Test data: 30 employees, 5 technicians and about 400 tickets from the last 60 days.
-- setseed makes random() return the same numbers every time, so the data is the same after every rebuild.
SELECT setseed(0.42);

INSERT INTO sla (priority, hours) VALUES
    ('high', 8),
    ('medium', 24),
    ('low', 72);

INSERT INTO technicians (full_name, support_line) VALUES
    ('Anna Kowalczyk', 1),
    ('Piotr Nowak', 1),
    ('Kasia Wrona', 1),
    ('Tomasz Lis', 2),
    ('Marek Zając', 2);

INSERT INTO employees (full_name, department, email)
SELECT
    first_names[1 + (i % 10)] || ' ' || last_names[1 + (i % 7)],
    departments[1 + (i % 5)],
    'user' || i || '@example.com'
FROM generate_series(1, 30) AS i,
     (SELECT ARRAY['Adam','Ewa','Jan','Ola','Michał','Zofia','Paweł','Magda','Kuba','Karol'] AS first_names,
             ARRAY['Kaczmarek','Mazur','Wójcik','Krawczyk','Piątek','Dudek','Sowa'] AS last_names,
             ARRAY['Sales','Finance','HR','Warehouse','Marketing'] AS departments) AS names;

-- Each category has a few typical titles
CREATE TEMP TABLE titles (category TEXT, title TEXT);
INSERT INTO titles VALUES
    ('hardware', 'Laptop does not turn on'),
    ('hardware', 'Second monitor not detected'),
    ('hardware', 'Keyboard keys not working'),
    ('software', 'Excel crashes when opening a file'),
    ('software', 'Need a new program installed'),
    ('software', 'Windows update stuck'),
    ('network', 'No internet on my desk'),
    ('network', 'VPN does not connect from home'),
    ('network', 'Wi-Fi keeps dropping in meeting room'),
    ('account', 'Password reset'),
    ('account', 'Account locked'),
    ('account', 'Need access to shared folder'),
    ('printer', 'Printer shows offline'),
    ('printer', 'Paper jam on 2nd floor printer'),
    ('email', 'Outlook does not sync'),
    ('email', 'Mailbox full');

INSERT INTO tickets (employee_id, technician_id, category, priority, title, status, created_at, closed_at)
SELECT
    employee_id,
    technician_id,
    category,
    priority,
    title,
    status,
    created_at,
    CASE WHEN status = 'closed'
         THEN created_at + make_interval(hours => (1 + floor(random() * hours_to_close))::int)
    END
FROM (
    SELECT
        1 + floor(random() * 30)::int AS employee_id,
        t.category,
        t.title,
        p.priority,
        p.hours_to_close,
        created_at,
        CASE
            WHEN created_at > now() - interval '2 days' AND random() < 0.6 THEN 'open'
            WHEN created_at > now() - interval '5 days' AND random() < 0.4 THEN 'in_progress'
            WHEN random() < 0.03 THEN 'open'
            ELSE 'closed'
        END AS status,
        CASE WHEN random() < 0.9 THEN 1 + floor(random() * 5)::int END AS technician_id
    FROM generate_series(1, 400) AS n
    CROSS JOIN LATERAL (
        -- "+ n * interval '0'" looks useless, but without a link to n Postgres runs this
        -- subquery only once and every ticket gets the same date
        SELECT date_trunc('minute', now() - random() * interval '60 days') + n * interval '0' AS created_at
    ) AS c
    CROSS JOIN LATERAL (
        SELECT category, title FROM titles ORDER BY random() + n * 0 LIMIT 1
    ) AS t
    CROSS JOIN LATERAL (
        -- most tickets are medium, some high, some low.
        -- hours_to_close is a bit longer than the SLA, so some tickets miss it
        SELECT * FROM (VALUES ('high', 12), ('medium', 36), ('low', 100)) AS v(priority, hours_to_close)
        ORDER BY CASE v.priority
                     WHEN 'high'   THEN random() * 3
                     WHEN 'medium' THEN random() * 1.5
                     ELSE random() * 2.5
                 END + n * 0
        LIMIT 1
    ) AS p
) AS raw;

-- About half of the open tickets are still waiting for someone to take them
UPDATE tickets SET technician_id = NULL WHERE status = 'open' AND id % 2 = 0;

-- A ticket in progress or closed must have a technician
UPDATE tickets SET technician_id = 1 + (id % 5) WHERE status <> 'open' AND technician_id IS NULL;

-- Closed tickets cannot be closed in the future
UPDATE tickets SET closed_at = now() WHERE closed_at > now();
