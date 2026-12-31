-- Replace both legacy cascades in one transaction, validating existing links.
ALTER TABLE event_income
    DROP CONSTRAINT event_income_event_id_fkey,
    ADD CONSTRAINT event_income_event_id_fkey FOREIGN KEY (event_id)
        REFERENCES events(id) ON DELETE RESTRICT;
ALTER TABLE event_expenses
    DROP CONSTRAINT event_expenses_event_id_fkey,
    ADD CONSTRAINT event_expenses_event_id_fkey FOREIGN KEY (event_id)
        REFERENCES events(id) ON DELETE RESTRICT;
