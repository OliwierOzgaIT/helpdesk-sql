-- Questions a helpdesk team lead asks every week, and the queries that answer them.
-- Run one at a time in psql or any SQL client.


-- 1. What is waiting right now? Open and in-progress tickets, most urgent and oldest first
SELECT t.id, t.priority, t.status, t.title, e.full_name AS requester,
       coalesce(tech.full_name, '(nobody)') AS technician,
       date_trunc('minute', now() - t.created_at) AS waiting_for
FROM tickets t
JOIN employees e ON e.id = t.employee_id
LEFT JOIN technicians tech ON tech.id = t.technician_id
WHERE t.status <> 'closed'
ORDER BY CASE t.priority WHEN 'high' THEN 1 WHEN 'medium' THEN 2 ELSE 3 END, t.created_at;


-- 2. Open tickets that nobody has taken yet
SELECT id, priority, title, created_at
FROM tickets
WHERE technician_id IS NULL AND status = 'open'
ORDER BY created_at;


-- 3. Open tickets that are already past their SLA
SELECT t.id, t.priority, t.title, t.created_at,
       t.created_at + make_interval(hours => s.hours) AS deadline
FROM tickets t
JOIN sla s ON s.priority = t.priority
WHERE t.status <> 'closed'
  AND now() > t.created_at + make_interval(hours => s.hours)
ORDER BY deadline;


-- 4. How many closed tickets met the SLA, by priority (last 30 days)
SELECT t.priority,
       count(*) AS closed,
       count(*) FILTER (WHERE t.closed_at <= t.created_at + make_interval(hours => s.hours)) AS in_sla,
       round(100.0 * count(*) FILTER (WHERE t.closed_at <= t.created_at + make_interval(hours => s.hours))
             / count(*), 1) AS in_sla_percent
FROM tickets t
JOIN sla s ON s.priority = t.priority
WHERE t.status = 'closed' AND t.created_at > now() - interval '30 days'
GROUP BY t.priority
ORDER BY in_sla_percent;


-- 5. Average time to close, by category
SELECT category,
       count(*) AS closed,
       round(avg(extract(epoch FROM closed_at - created_at) / 3600)::numeric, 1) AS avg_hours,
       round((percentile_cont(0.5) WITHIN GROUP (ORDER BY extract(epoch FROM closed_at - created_at) / 3600))::numeric, 1) AS median_hours
FROM tickets
WHERE status = 'closed'
GROUP BY category
ORDER BY avg_hours DESC;


-- 6. Workload: open tickets and tickets closed in the last 7 days, per technician
SELECT tech.full_name, tech.support_line,
       count(*) FILTER (WHERE t.status <> 'closed') AS open_now,
       count(*) FILTER (WHERE t.status = 'closed' AND t.closed_at > now() - interval '7 days') AS closed_last_7_days
FROM technicians tech
LEFT JOIN tickets t ON t.technician_id = tech.id
GROUP BY tech.id
ORDER BY open_now DESC, closed_last_7_days DESC;


-- 7. Which department sends the most tickets, and about what
SELECT e.department, t.category, count(*) AS tickets
FROM tickets t
JOIN employees e ON e.id = t.employee_id
GROUP BY e.department, t.category
HAVING count(*) >= 15
ORDER BY tickets DESC;


-- 8. New tickets per day in the last 14 days (days with no tickets show 0)
SELECT d::date AS day, count(t.id) AS new_tickets
FROM generate_series(current_date - 13, current_date, interval '1 day') AS d
LEFT JOIN tickets t ON t.created_at::date = d::date
GROUP BY d
ORDER BY d;


-- 9. The same person with the same problem again within 7 days.
--    Often means the first fix did not really work.
--    (My first version matched only the category and returned 86 rows, which was useless.)
SELECT e.full_name, x.title, x.prev_created, x.created_at
FROM (
    SELECT employee_id, title, created_at,
           lag(created_at) OVER (PARTITION BY employee_id, title ORDER BY created_at) AS prev_created
    FROM tickets
) x
JOIN employees e ON e.id = x.employee_id
WHERE x.created_at - x.prev_created < interval '7 days'
ORDER BY x.created_at DESC;


-- 10. A view for the daily morning report, so nobody has to remember query 1
CREATE OR REPLACE VIEW morning_report AS
SELECT t.priority,
       count(*) AS not_closed,
       count(*) FILTER (WHERE t.technician_id IS NULL) AS unassigned,
       count(*) FILTER (WHERE now() > t.created_at + make_interval(hours => s.hours)) AS past_sla
FROM tickets t
JOIN sla s ON s.priority = t.priority
WHERE t.status <> 'closed'
GROUP BY t.priority;

SELECT * FROM morning_report;
