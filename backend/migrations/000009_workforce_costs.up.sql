ALTER TABLE workers ADD COLUMN address varchar(500);

-- Keep assignment history. Reassignment gets a new ID, so stale requests
-- cannot change the replacement assignment or pay the wrong wage.
ALTER TABLE event_workers ADD COLUMN removed_at timestamptz;
ALTER TABLE event_workers DROP CONSTRAINT event_workers_event_id_worker_id_key;
CREATE UNIQUE INDEX event_workers_current_unique ON event_workers(event_id, worker_id)
    WHERE removed_at IS NULL;
CREATE VIEW current_event_workers AS
    SELECT *, coalesce(earned_wage, agreed_wage) AS wage_cost
    FROM event_workers WHERE removed_at IS NULL;

-- One expense per current assignment. Negative IDs keep these read-only
-- entries disjoint from user-entered expense IDs. Finance uses UTC dates.
CREATE VIEW event_expenses_with_wages AS
    SELECT id, event_id, description, amount, created_at, ''::text AS source
    FROM event_expenses
    UNION ALL
    SELECT -a.id, a.event_id, w.name || ' · ' || a.work_role,
           a.wage_cost,
           e.event_date::timestamp AT TIME ZONE 'UTC',
           CASE WHEN a.earned_wage IS NULL THEN 'worker_estimate' ELSE 'worker_wage' END
    FROM current_event_workers a
    JOIN workers w ON w.id = a.worker_id
    JOIN events e ON e.id = a.event_id;
