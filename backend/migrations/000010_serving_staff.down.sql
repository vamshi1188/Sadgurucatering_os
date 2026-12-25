DO $$
BEGIN
    IF EXISTS (SELECT FROM serving_groups)
       OR EXISTS (SELECT FROM worker_payments WHERE payer IS NOT NULL OR actor_id IS DISTINCT FROM recorded_by) THEN
        RAISE EXCEPTION 'Cannot remove serving or payment audit history. Preserve schema and deploy a forward fix.';
    END IF;
END $$;
CREATE OR REPLACE VIEW event_expenses_with_wages AS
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
DROP TABLE serving_payments, serving_group_history, serving_groups;
DROP FUNCTION audit_serving_group();
DROP INDEX worker_payments_date_idx;
ALTER TABLE worker_payments DROP COLUMN payer, DROP COLUMN actor_id;
DROP TABLE owner_payers;
