-- Only for empty test installations. Application rollback can retain version 13.
LOCK TABLE events, event_income, event_expenses IN ACCESS EXCLUSIVE MODE;
DO $$
BEGIN
    IF EXISTS (SELECT FROM events) THEN
        RAISE EXCEPTION 'Cannot restore cascading deletion while events exist';
    END IF;
END $$;
ALTER TABLE event_income
    DROP CONSTRAINT event_income_event_id_fkey,
    ADD CONSTRAINT event_income_event_id_fkey FOREIGN KEY (event_id)
        REFERENCES events(id) ON DELETE CASCADE;
ALTER TABLE event_expenses
    DROP CONSTRAINT event_expenses_event_id_fkey,
    ADD CONSTRAINT event_expenses_event_id_fkey FOREIGN KEY (event_id)
        REFERENCES events(id) ON DELETE CASCADE;
