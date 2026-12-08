-- Tables for a small IT helpdesk

CREATE TABLE employees (
    id          SERIAL PRIMARY KEY,
    full_name   TEXT NOT NULL,
    department  TEXT NOT NULL,
    email       TEXT NOT NULL UNIQUE
);

CREATE TABLE technicians (
    id          SERIAL PRIMARY KEY,
    full_name   TEXT NOT NULL,
    support_line SMALLINT NOT NULL CHECK (support_line IN (1, 2))
);

-- How many hours we have to close a ticket, by priority
CREATE TABLE sla (
    priority    TEXT PRIMARY KEY,
    hours       INT NOT NULL
);

CREATE TABLE tickets (
    id            SERIAL PRIMARY KEY,
    employee_id   INT NOT NULL REFERENCES employees(id),
    technician_id INT REFERENCES technicians(id),   -- NULL = nobody took it yet
    category      TEXT NOT NULL,
    priority      TEXT NOT NULL REFERENCES sla(priority),
    title         TEXT NOT NULL,
    status        TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'in_progress', 'closed')),
    created_at    TIMESTAMP NOT NULL DEFAULT now(),
    closed_at     TIMESTAMP,
    CHECK (closed_at IS NULL OR closed_at >= created_at)
);

CREATE INDEX idx_tickets_status ON tickets(status);
CREATE INDEX idx_tickets_created ON tickets(created_at);
