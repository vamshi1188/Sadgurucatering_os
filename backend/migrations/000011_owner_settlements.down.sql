DO $$
BEGIN
    IF EXISTS(SELECT FROM owner_claims) OR EXISTS(SELECT FROM owner_settlements)
       OR EXISTS(SELECT FROM event_expenses WHERE expense_date IS NOT NULL OR recorded_by IS NOT NULL
          OR payer IS NOT NULL OR payment_method IS NOT NULL OR payment_reference IS NOT NULL OR request_id IS NOT NULL)
    THEN RAISE EXCEPTION 'owner financial history exists, refusing rollback';
    END IF;
END $$;
DROP VIEW owner_ledger;
DROP TRIGGER personal_worker_payment ON worker_payments;
DROP TRIGGER personal_serving_payment ON serving_payments;
DROP TRIGGER personal_expense ON event_expenses;
DROP TRIGGER protect_expenses ON event_expenses;
DROP TABLE owner_requests,owner_reversals,owner_allocations,owner_settlements,owner_claims;
DROP FUNCTION immutable_owner_record(),reverse_settlement(),allocate_claim(),create_owner_claim();
ALTER TABLE event_expenses DROP COLUMN expense_date, DROP COLUMN recorded_by,
    DROP COLUMN payer, DROP COLUMN payment_method, DROP COLUMN payment_reference,
    DROP COLUMN request_id, DROP COLUMN classified_by, DROP COLUMN classified_at;
