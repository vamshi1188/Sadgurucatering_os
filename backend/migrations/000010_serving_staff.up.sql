-- Personal funding identities are independent of application user accounts.
CREATE TABLE owner_payers (
    code text PRIMARY KEY CHECK (code IN ('me', 'dad'))
);
INSERT INTO owner_payers VALUES ('me'), ('dad');

ALTER TABLE worker_payments
    ADD COLUMN payer text REFERENCES owner_payers(code),
    ADD COLUMN actor_id bigint;
-- Preserve the original recorder if the live user account is deleted.
UPDATE worker_payments SET actor_id = recorded_by WHERE recorded_by IS NOT NULL;

CREATE TABLE serving_groups (
    id bigserial PRIMARY KEY,
    event_id bigint UNIQUE NOT NULL REFERENCES events(id) ON DELETE RESTRICT,
    headcount integer NOT NULL CHECK (headcount BETWEEN 1 AND 100000),
    wage_per_person numeric(12,2) NOT NULL CHECK (wage_per_person > 0 AND wage_per_person <> 'NaN'),
    wage_cost numeric(12,2) GENERATED ALWAYS AS (headcount * wage_per_person) STORED,
    version bigint NOT NULL DEFAULT 1,
    confirmed_at timestamptz,
    actor_id bigint NOT NULL CHECK (actor_id > 0),
    updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE serving_group_history (
    group_id bigint NOT NULL REFERENCES serving_groups(id) ON DELETE RESTRICT,
    version bigint NOT NULL,
    actor_id bigint NOT NULL,
    headcount integer NOT NULL,
    wage_per_person numeric(12,2) NOT NULL,
    confirmed_at timestamptz,
    updated_at timestamptz NOT NULL,
    PRIMARY KEY(group_id, version)
);
CREATE FUNCTION audit_serving_group() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'UPDATE' AND (
        OLD.confirmed_at IS NOT NULL OR OLD.event_id <> NEW.event_id OR NEW.version <> OLD.version + 1
    ) THEN RAISE EXCEPTION 'Serving group cannot be changed'; END IF;
    INSERT INTO serving_group_history(group_id, version, actor_id, headcount, wage_per_person, confirmed_at, updated_at)
        VALUES (NEW.id, NEW.version, NEW.actor_id, NEW.headcount, NEW.wage_per_person, NEW.confirmed_at, NEW.updated_at);
    RETURN NEW;
END $$;
CREATE TRIGGER audit_serving_changes AFTER INSERT OR UPDATE ON serving_groups
    FOR EACH ROW EXECUTE FUNCTION audit_serving_group();

CREATE TABLE serving_payments (
    id bigserial PRIMARY KEY,
    group_id bigint NOT NULL REFERENCES serving_groups(id) ON DELETE RESTRICT,
    amount numeric(12,2) NOT NULL CHECK (amount > 0 AND amount <> 'NaN'),
    payment_date date NOT NULL,
    payment_method varchar(16) NOT NULL CHECK (payment_method IN ('cash','upi','bank_transfer','other')),
    payment_reference varchar(150),
    request_id uuid NOT NULL UNIQUE CHECK (request_id <> '00000000-0000-0000-0000-000000000000'),
    payer text REFERENCES owner_payers(code),
    recorded_by bigint NOT NULL CHECK (recorded_by > 0),
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX serving_payments_group_idx ON serving_payments(group_id, payment_date, id);
CREATE INDEX serving_payments_date_idx ON serving_payments(payment_date, id);
CREATE INDEX worker_payments_date_idx ON worker_payments(payment_date, id);

-- Keep natural positive IDs for manual expenses. Reserve negative even and
-- negative odd IDs for the two distinct assignment sources.
CREATE OR REPLACE VIEW event_expenses_with_wages AS
    SELECT id, event_id, description, amount, created_at, ''::text AS source
    FROM event_expenses
    UNION ALL
    SELECT -2*a.id, a.event_id, w.name || ' · ' || a.work_role, a.wage_cost,
           e.event_date::timestamp AT TIME ZONE 'UTC',
           CASE WHEN a.earned_wage IS NULL THEN 'worker_estimate' ELSE 'worker_wage' END
    FROM current_event_workers a
    JOIN workers w ON w.id = a.worker_id
    JOIN events e ON e.id = a.event_id
    UNION ALL
    SELECT 1-2*g.id, g.event_id, 'Serving staff × ' || g.headcount, g.wage_cost,
           e.event_date::timestamp AT TIME ZONE 'UTC',
           CASE WHEN g.confirmed_at IS NULL THEN 'serving_estimate' ELSE 'serving_wage' END
    FROM serving_groups g JOIN events e ON e.id = g.event_id;
