-- Aggregate payments by assignment before joining so multiple payments
-- cannot multiply wages or inflate the number of assignments.
WITH eligible AS (
    SELECT id,event_date FROM events WHERE $1::date IS NULL OR event_date BETWEEN $1 AND $2::date
), wages AS (
    SELECT e.id, e.event_date, a.worker_id, 1 AS people, a.wage_cost,
           a.earned_wage IS NOT NULL AS confirmed, p.allocated
    FROM eligible e JOIN current_event_workers a ON a.event_id=e.id
    LEFT JOIN (SELECT event_worker_id,sum(amount) allocated FROM worker_payments GROUP BY 1) p
        ON p.event_worker_id=a.id
    UNION ALL
    SELECT e.id, e.event_date, NULL, g.headcount, g.wage_cost, g.confirmed_at IS NOT NULL, p.allocated
    FROM eligible e JOIN serving_groups g ON g.event_id=e.id
    LEFT JOIN (SELECT group_id,sum(amount) allocated FROM serving_payments GROUP BY 1) p
        ON p.group_id=g.id
), summary AS (
    SELECT min(event_date) AS first_date, max(event_date) AS last_date,
           count(DISTINCT id) AS events, count(DISTINCT worker_id) FILTER (WHERE confirmed AND event_date<=$3) AS worked,
           count(worker_id) AS regular, coalesce(sum(people) FILTER (WHERE worker_id IS NULL),0) AS serving,
           coalesce(sum(people) FILTER (WHERE NOT confirmed),0) AS unconfirmed,
           coalesce(sum(wage_cost) FILTER (WHERE worker_id IS NOT NULL),0.00) AS regular_wages,
           coalesce(sum(wage_cost) FILTER (WHERE worker_id IS NULL),0.00) AS serving_wages,
           coalesce(sum(wage_cost) FILTER (WHERE confirmed),0.00) AS confirmed,
           coalesce(sum(wage_cost) FILTER (WHERE NOT confirmed),0.00) AS estimated,
           coalesce(sum(allocated),0.00) AS allocated
    FROM wages
), payments AS (
    SELECT payment_date,amount FROM worker_payments
    UNION ALL SELECT payment_date,amount FROM serving_payments
), paid AS (
    SELECT min(payment_date) AS first_payment, max(payment_date) AS last_payment,
           coalesce(sum(amount),0.00) AS paid_in_period
    FROM payments WHERE $1 IS NULL OR payment_date BETWEEN $1 AND $2
)
SELECT jsonb_build_object(
    'from',coalesce($1,least(first_date,first_payment),$3::date),
    'to',coalesce($2,greatest(last_date,last_payment),$3::date),'events',events,
    'active_workers',(SELECT count(*) FROM workers WHERE active),'unique_workers',worked,
    'regular_assignments',regular,'serving_assignments',serving,'unconfirmed',unconfirmed,
    'regular_wages',regular_wages::text,'serving_wages',serving_wages::text,
    'labour_cost',(regular_wages+serving_wages)::text,'confirmed',confirmed::text,
    'estimated',estimated::text,'allocated',allocated::text,'outstanding',(confirmed-allocated)::text,
    'settled_percent',round(100*allocated/nullif(confirmed,0),2)::text,
    'paid_in_period',paid_in_period::text
) FROM summary CROSS JOIN paid
