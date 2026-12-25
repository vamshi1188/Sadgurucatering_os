-- $1/$2 current, $3/$4 comparison (NULL for all time), $5 business date.
selected AS (
    SELECT * FROM items
    WHERE $1::date IS NULL OR day BETWEEN $1 AND $2::date OR day BETWEEN $3::date AND $4::date
), spans(is_current, start_date, end_date) AS (
    SELECT true, coalesce($1,min(day),$5::date), coalesce($2,max(day),$5::date) FROM selected
    UNION ALL SELECT false,$3,$4
), totals AS (
    SELECT is_current,start_date,end_date,count(day) AS records,
           coalesce(sum(income),0.00) AS income, coalesce(sum(expenses),0.00) AS expenses,
           coalesce(sum(income-expenses),0.00) AS profit, coalesce(sum(estimated),0.00) AS estimated
    FROM spans LEFT JOIN selected ON day BETWEEN start_date AND end_date
    GROUP BY is_current,start_date,end_date
), periods AS (
    SELECT *, jsonb_build_object(
        'from', start_date, 'to', end_date, 'records', records, 'estimated', estimated::text,
        'income', income::text, 'expenses', expenses::text, 'profit', profit::text,
        'margin', round(100*profit/nullif(income,0),2)::text
    ) AS summary FROM totals
), resolution AS (
    SELECT start_date,end_date,records,
           CASE WHEN end_date-start_date<63 THEN 'day'
                WHEN end_date-start_date<1461 THEN 'month' ELSE 'year' END AS bucket
    FROM totals WHERE is_current
), history AS (
    SELECT date_trunc(bucket, day::timestamp) AS point,
           count(*) AS records, sum(income) AS income, sum(expenses) AS expenses
    FROM selected CROSS JOIN resolution WHERE day BETWEEN start_date AND end_date
    GROUP BY 1
), series AS (
    SELECT tick::date AS date, coalesce(h.records,0) AS records,
           coalesce(h.income,0.00)::text AS income, coalesce(h.expenses,0.00)::text AS expenses,
           coalesce(h.income-h.expenses,0.00)::text AS profit
    FROM resolution r CROSS JOIN LATERAL generate_series(
        date_trunc(bucket,start_date::timestamp), end_date::timestamp, ('1 ' || bucket)::interval
    ) tick
    LEFT JOIN history h ON h.point=tick
    WHERE r.records>0 AND (r.end_date-r.start_date<=80000 OR h.point IS NOT NULL)
)
SELECT jsonb_build_object(
    'current',c.summary,
    'previous',CASE WHEN p.start_date IS NOT NULL THEN p.summary END,
    'change',CASE WHEN p.start_date IS NOT NULL THEN jsonb_build_object(
        'income',(c.income-p.income)::text,'expenses',(c.expenses-p.expenses)::text,
        'profit',(c.profit-p.profit)::text,
        'income_percent',CASE WHEN p.income>0 THEN round(100*(c.income-p.income)/p.income,2)::text END,
        'expenses_percent',CASE WHEN p.expenses>0 THEN round(100*(c.expenses-p.expenses)/p.expenses,2)::text END,
        'profit_percent',CASE WHEN p.profit>0 THEN round(100*(c.profit-p.profit)/p.profit,2)::text END
    ) END,
    'bucket', (SELECT bucket FROM resolution),
    'trend', coalesce((SELECT jsonb_agg(series ORDER BY date) FROM series),'[]')
)
FROM periods c CROSS JOIN periods p WHERE c.is_current AND NOT p.is_current
