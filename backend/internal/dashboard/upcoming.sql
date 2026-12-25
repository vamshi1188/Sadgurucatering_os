WITH days AS (
    SELECT $1::date+i AS date,count(e.id) AS events,coalesce(sum(e.guest_count),0) AS guests
    FROM generate_series(1,30) i LEFT JOIN events e ON e.event_date=$1::date+i AND e.status<>'completed'
    GROUP BY i
)
SELECT jsonb_build_object(
    'tomorrow', (SELECT to_jsonb(days) FROM days WHERE date=$1::date+1),
    'week',jsonb_build_object('events',sum(events) FILTER(WHERE date<=$1::date+7),
                              'guests',sum(guests) FILTER(WHERE date<=$1::date+7)),
    'month',jsonb_build_object('events',sum(events),'guests',sum(guests)),
    'days',jsonb_agg(days ORDER BY date) FILTER(WHERE date<=$1::date+7)
) FROM days
