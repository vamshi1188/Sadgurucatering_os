-- Unknown historical payers and dates stay NULL. User IDs are audit snapshots,
-- not foreign keys that disappear when an operator's account is removed.
ALTER TABLE event_expenses
    ADD COLUMN expense_date date,
    ADD COLUMN recorded_by bigint CHECK (recorded_by > 0),
    ADD COLUMN payer text REFERENCES owner_payers(code),
    ADD COLUMN payment_method text CHECK (payment_method IN ('cash','upi','bank_transfer','other')),
    ADD COLUMN payment_reference varchar(150),
    ADD COLUMN request_id uuid UNIQUE,
    ADD COLUMN classified_by bigint CHECK (classified_by > 0),
    ADD COLUMN classified_at timestamptz,
    ADD CONSTRAINT owner_classification CHECK (
        (payer IS NULL AND classified_by IS NULL AND classified_at IS NULL) OR
        (payer IS NOT NULL AND classified_by IS NOT NULL AND classified_at IS NOT NULL
            AND amount <> 'NaN'::numeric)
    );
CREATE INDEX expense_business_date ON event_expenses (expense_date);

CREATE TABLE owner_claims (
    id bigserial PRIMARY KEY,
    payer text NOT NULL REFERENCES owner_payers(code),
    event_id bigint NOT NULL REFERENCES events(id) ON DELETE RESTRICT,
    expense_id bigint UNIQUE REFERENCES event_expenses(id) ON DELETE RESTRICT,
    worker_payment_id bigint UNIQUE REFERENCES worker_payments(id) ON DELETE RESTRICT,
    serving_payment_id bigint UNIQUE REFERENCES serving_payments(id) ON DELETE RESTRICT,
    spent_on date NOT NULL,
    amount numeric(12,2) NOT NULL CHECK (amount > 0 AND amount <> 'NaN'::numeric),
    allocated numeric(12,2) NOT NULL DEFAULT 0 CHECK (allocated BETWEEN 0 AND amount),
    last_reversal date,
    created_at timestamptz NOT NULL DEFAULT now(),
    UNIQUE (id,payer),
    CHECK (num_nonnulls(expense_id,worker_payment_id,serving_payment_id)=1)
);
CREATE INDEX claim_event ON owner_claims(event_id);
CREATE INDEX claim_period ON owner_claims(payer,spent_on,id);

-- The payment and its liability commit together. No assignment or wage
-- confirmation writes here, and legacy payments with unknown payers are skipped.
CREATE FUNCTION create_owner_claim() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.payer IS NULL THEN RETURN NEW; END IF;
    IF TG_TABLE_NAME='worker_payments' THEN
        INSERT INTO owner_claims(payer,event_id,worker_payment_id,spent_on,amount)
        SELECT NEW.payer,event_id,NEW.id,NEW.payment_date,NEW.amount
        FROM event_workers WHERE id=NEW.event_worker_id;
    ELSIF TG_TABLE_NAME='serving_payments' THEN
        INSERT INTO owner_claims(payer,event_id,serving_payment_id,spent_on,amount)
        SELECT NEW.payer,event_id,NEW.id,NEW.payment_date,NEW.amount
        FROM serving_groups WHERE id=NEW.group_id;
    ELSE
        INSERT INTO owner_claims(payer,event_id,expense_id,spent_on,amount)
        VALUES (NEW.payer,NEW.event_id,NEW.id,
            coalesce(NEW.expense_date,(NEW.created_at AT TIME ZONE 'Asia/Kolkata')::date),NEW.amount);
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER personal_worker_payment AFTER INSERT ON worker_payments
    FOR EACH ROW EXECUTE FUNCTION create_owner_claim();
CREATE TRIGGER personal_serving_payment AFTER INSERT ON serving_payments
    FOR EACH ROW EXECUTE FUNCTION create_owner_claim();
CREATE TRIGGER personal_expense AFTER INSERT OR UPDATE OF payer ON event_expenses
    FOR EACH ROW EXECUTE FUNCTION create_owner_claim();

-- Cover a staged rollout through version 10 without classifying legacy rows.
INSERT INTO owner_claims(payer,event_id,worker_payment_id,spent_on,amount)
    SELECT p.payer,w.event_id,p.id,p.payment_date,p.amount
    FROM worker_payments p JOIN event_workers w ON w.id=p.event_worker_id WHERE p.payer IS NOT NULL;
INSERT INTO owner_claims(payer,event_id,serving_payment_id,spent_on,amount)
    SELECT p.payer,g.event_id,p.id,p.payment_date,p.amount
    FROM serving_payments p JOIN serving_groups g ON g.id=p.group_id WHERE p.payer IS NOT NULL;

CREATE TABLE owner_requests (
    request_id uuid PRIMARY KEY,
    fingerprint bytea NOT NULL,
    response jsonb,
    created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE owner_settlements (
    id bigserial PRIMARY KEY,
    payer text NOT NULL REFERENCES owner_payers(code),
    payment_date date NOT NULL,
    payment_method text NOT NULL CHECK (payment_method IN ('cash','upi','bank_transfer','other')),
    payment_reference varchar(150) NOT NULL,
    request_id uuid NOT NULL UNIQUE,
    recorded_by bigint NOT NULL CHECK (recorded_by > 0),
    created_at timestamptz NOT NULL DEFAULT now(),
    UNIQUE(id,payer)
);
CREATE INDEX settlement_period ON owner_settlements(payer,payment_date,id);

CREATE TABLE owner_allocations (
    settlement_id bigint NOT NULL,
    claim_id bigint NOT NULL,
    payer text NOT NULL,
    amount numeric(12,2) NOT NULL CHECK (amount > 0 AND amount <> 'NaN'::numeric),
    PRIMARY KEY (settlement_id,claim_id),
    FOREIGN KEY (settlement_id,payer) REFERENCES owner_settlements(id,payer),
    FOREIGN KEY (claim_id,payer) REFERENCES owner_claims(id,payer)
);
CREATE INDEX allocation_claim ON owner_allocations(claim_id);
CREATE TABLE owner_reversals (
    settlement_id bigint PRIMARY KEY REFERENCES owner_settlements(id),
    payment_date date NOT NULL,
    reason varchar(255) NOT NULL CHECK (btrim(reason)<>''),
    request_id uuid NOT NULL UNIQUE,
    recorded_by bigint NOT NULL CHECK (recorded_by > 0),
    created_at timestamptz NOT NULL DEFAULT now()
);

-- The bounded balance is a materialized concurrency guard. The immutable
-- allocations and dated reversals are the source for historical statements.
CREATE FUNCTION allocate_claim() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    UPDATE owner_claims c SET allocated=c.allocated+NEW.amount
    FROM owner_settlements s
    WHERE s.id=NEW.settlement_id AND c.id=NEW.claim_id AND c.payer=NEW.payer
      AND s.payment_date>=c.spent_on
      AND (c.last_reversal IS NULL OR s.payment_date>=c.last_reversal)
      AND NOT EXISTS(SELECT 1 FROM owner_reversals WHERE settlement_id=s.id);
    IF NOT FOUND THEN
        RAISE EXCEPTION 'ineligible allocation' USING ERRCODE='23514';
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER allocate_payment BEFORE INSERT ON owner_allocations
    FOR EACH ROW EXECUTE FUNCTION allocate_claim();

CREATE FUNCTION reverse_settlement() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.payment_date < (SELECT payment_date FROM owner_settlements WHERE id=NEW.settlement_id) THEN
        RAISE EXCEPTION 'invalid reversal date' USING ERRCODE='23514';
    END IF;
    UPDATE owner_claims c SET allocated=c.allocated-a.amount,
        last_reversal=greatest(c.last_reversal,NEW.payment_date)
    FROM owner_allocations a WHERE a.claim_id=c.id AND a.settlement_id=NEW.settlement_id;
    RETURN NEW;
END $$;
CREATE TRIGGER restore_balance AFTER INSERT ON owner_reversals
    FOR EACH ROW EXECUTE FUNCTION reverse_settlement();

CREATE FUNCTION immutable_owner_record() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'financial history is immutable' USING ERRCODE='23514';
END $$;
CREATE TRIGGER protect_expenses BEFORE UPDATE ON event_expenses
    FOR EACH ROW WHEN (OLD.payer IS NOT NULL) EXECUTE FUNCTION immutable_owner_record();
CREATE TRIGGER protect_settlements BEFORE UPDATE OR DELETE ON owner_settlements
    FOR EACH ROW EXECUTE FUNCTION immutable_owner_record();
CREATE TRIGGER protect_allocations BEFORE UPDATE OR DELETE ON owner_allocations
    FOR EACH ROW EXECUTE FUNCTION immutable_owner_record();
CREATE TRIGGER protect_reversals BEFORE UPDATE OR DELETE ON owner_reversals
    FOR EACH ROW EXECUTE FUNCTION immutable_owner_record();

CREATE VIEW owner_ledger AS
    SELECT c.id claim_id, c.spent_on activity_date, c.amount spent, 0.00 received,
           NULL::bigint settlement_id, 'claim'::text kind, c.created_at,
           coalesce(e.recorded_by,w.actor_id,s.recorded_by) recorded_by,
           coalesce(e.payment_method,w.payment_method,s.payment_method,'') payment_method,
           coalesce(e.payment_reference,w.payment_reference,s.payment_reference,'') payment_reference
    FROM owner_claims c LEFT JOIN event_expenses e ON e.id=c.expense_id
    LEFT JOIN worker_payments w ON w.id=c.worker_payment_id
    LEFT JOIN serving_payments s ON s.id=c.serving_payment_id
    UNION ALL
    SELECT a.claim_id,h.payment_date,0.00,a.amount,a.settlement_id,'payment',
           h.created_at,h.recorded_by,h.payment_method,h.payment_reference
    FROM owner_allocations a JOIN owner_settlements h ON h.id=a.settlement_id
    UNION ALL
    SELECT a.claim_id,r.payment_date,0.00,-a.amount,a.settlement_id,'reversal',
           r.created_at,r.recorded_by,'',r.reason
    FROM owner_allocations a JOIN owner_reversals r USING(settlement_id);
