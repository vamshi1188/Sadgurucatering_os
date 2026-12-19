-- The old schema cannot represent removed assignments or addresses. Refuse
-- a lossy downgrade, including one that would silently restore cancelled costs.
DO $$
BEGIN
    IF EXISTS (SELECT FROM event_workers WHERE removed_at IS NOT NULL)
       OR EXISTS (SELECT FROM workers WHERE address IS NOT NULL) THEN
        RAISE EXCEPTION 'Cannot downgrade without losing workforce changes';
    END IF;
END $$;
DROP VIEW event_expenses_with_wages;
DROP VIEW current_event_workers;
DROP INDEX event_workers_current_unique;
ALTER TABLE event_workers ADD UNIQUE (event_id, worker_id);
ALTER TABLE event_workers DROP COLUMN removed_at;
ALTER TABLE workers DROP COLUMN address;
