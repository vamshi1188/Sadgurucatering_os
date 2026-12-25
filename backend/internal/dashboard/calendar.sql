-- $1/$2 optional inclusive dates, $3 status, $4 staffing, $5 future only,
-- $6 plain-text search, $7/$8 offset/limit, $9 current Indian date.
WITH schedule AS (
    SELECT e.id,e.title,e.event_date,e.venue,e.guest_count,e.status,e.created_at,e.updated_at,
           coalesce(a.n,0) AS regular_assignments,coalesce(g.headcount,0) AS serving_assignments,
           a.n IS NOT NULL OR g.id IS NOT NULL AS staffed
    FROM events e
    LEFT JOIN (SELECT event_id,count(*) AS n FROM current_event_workers GROUP BY event_id) a ON a.event_id=e.id
    LEFT JOIN serving_groups g ON g.event_id=e.id
    WHERE ($1::date IS NULL OR e.event_date BETWEEN $1 AND $2::date)
      AND ($3::text='' OR e.status=$3)
      AND (NOT $5::boolean OR (e.event_date>=$9::date AND e.status<>'completed'))
      AND ($6::text='' OR strpos(lower(e.title),lower($6))>0 OR strpos(lower(e.venue),lower($6))>0)
), filtered AS (
    SELECT * FROM schedule WHERE CASE $4::text
        WHEN 'assigned' THEN staffed WHEN 'unassigned' THEN NOT staffed
        WHEN 'repeat' THEN EXISTS (
            SELECT 1 FROM current_event_workers a
            JOIN current_event_workers b ON a.worker_id=b.worker_id AND a.event_id<>b.event_id
            JOIN events other ON other.id=b.event_id AND other.event_date=schedule.event_date
            WHERE a.event_id=schedule.id
        )
        WHEN 'regular' THEN regular_assignments>0 WHEN 'serving' THEN serving_assignments>0 ELSE true END
), page AS (
    SELECT * FROM filtered ORDER BY event_date,id OFFSET $7 LIMIT $8
), assignments AS (
    SELECT worker_id,event_date,count(*) AS n FROM filtered f
    JOIN current_event_workers a ON a.event_id=f.id GROUP BY worker_id,event_date
), markers AS (
    SELECT event_date AS date,count(*) AS events,sum(guest_count) AS guests
    FROM filtered WHERE $1 IS NOT NULL GROUP BY event_date
)
SELECT jsonb_build_object(
    'events',coalesce((SELECT jsonb_agg(page ORDER BY event_date,id) FROM page),'[]'),
    'days',coalesce((SELECT jsonb_agg(markers ORDER BY date) FROM markers),'[]'),
    'total',count(*),'upcoming',count(*) FILTER(WHERE status='upcoming'),
    'running',count(*) FILTER(WHERE status='running'),'completed',count(*) FILTER(WHERE status='completed'),
    'guests',coalesce(sum(guest_count),0),
    'unique_workers',(SELECT count(DISTINCT worker_id) FROM assignments),
    'repeat_workers',(SELECT count(DISTINCT worker_id) FROM assignments WHERE n>1),
    'regular_assignments',coalesce(sum(regular_assignments),0),
    'serving_assignments',coalesce(sum(serving_assignments),0),
    'assigned',count(*) FILTER(WHERE staffed),'unassigned',count(*) FILTER(WHERE NOT staffed)
) FROM filtered
