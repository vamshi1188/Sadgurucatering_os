-- Reserve each logical income request in the same transaction as its entry.
-- Retain a tombstone after deletion so a delayed retry cannot recreate income.
CREATE TABLE income_requests (
    request_id uuid PRIMARY KEY CHECK (request_id <> '00000000-0000-0000-0000-000000000000'::uuid),
    fingerprint bytea NOT NULL CHECK (octet_length(fingerprint) = 32),
    income_id bigint UNIQUE REFERENCES event_income(id) ON DELETE SET NULL,
    created_at timestamptz NOT NULL DEFAULT now()
);
