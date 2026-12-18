
CREATE TABLE workers (
    id BIGSERIAL PRIMARY KEY,
    name VARCHAR(150) NOT NULL CHECK (btrim(name) <> ''),
    phone VARCHAR(30),
    default_role VARCHAR(80),
    active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_workers_name
    ON workers (lower(name));


CREATE TABLE event_workers (
    id BIGSERIAL PRIMARY KEY,
    event_id BIGINT NOT NULL
        REFERENCES events(id) ON DELETE RESTRICT,
    worker_id BIGINT NOT NULL
        REFERENCES workers(id) ON DELETE RESTRICT,
    work_role VARCHAR(80) NOT NULL
        CHECK (btrim(work_role) <> ''),
    agreed_wage NUMERIC(12,2) NOT NULL
        CHECK (
            agreed_wage >= 0
            AND agreed_wage <> 'NaN'::numeric
        ),
    earned_wage NUMERIC(12,2)
        CHECK (
            earned_wage >= 0
            AND earned_wage <> 'NaN'::numeric
        ),
    notes VARCHAR(500),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    UNIQUE (event_id, worker_id)
);

CREATE INDEX idx_event_workers_worker_id
    ON event_workers (worker_id);


CREATE TABLE worker_payments (
    id BIGSERIAL PRIMARY KEY,
    event_worker_id BIGINT NOT NULL
        REFERENCES event_workers(id) ON DELETE RESTRICT,
    amount NUMERIC(12,2) NOT NULL
        CHECK (
            amount > 0
            AND amount <> 'NaN'::numeric
        ),
    payment_date DATE NOT NULL,
    payment_method VARCHAR(16) NOT NULL
        CHECK (
            payment_method IN (
                'cash',
                'upi',
                'bank_transfer',
                'other'
            )
        ),
    payment_reference VARCHAR(150),
    request_id UUID NOT NULL UNIQUE,
    recorded_by BIGINT
        REFERENCES users(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_worker_payments_assignment
    ON worker_payments (
        event_worker_id,
        payment_date,
        id
    );
