package dashboard

import _ "embed"

// One row per economic item. A wage is costed on its event date in this
// series, including an estimate until earnings are confirmed.
const eventCosts = `
WITH items(day, income, expenses, estimated) AS (
  SELECT e.event_date, i.amount, 0.00, 0.00
  FROM events e JOIN event_income i ON i.event_id=e.id
  UNION ALL
  SELECT e.event_date, 0.00, x.amount,
         CASE WHEN x.source IN ('worker_estimate','serving_estimate') THEN x.amount ELSE 0.00 END
  FROM events e JOIN event_expenses_with_wages x ON x.event_id=e.id
),`

// Dated activity uses actual payments, never wage accruals, estimates or
// owner liability transfers. Legacy manual expenses lack an expense date.
const transactions = `
WITH items(day, income, expenses, estimated) AS (
  SELECT (created_at AT TIME ZONE 'Asia/Kolkata')::date, amount, 0.00, 0.00 FROM event_income
  UNION ALL
  SELECT coalesce(expense_date,(created_at AT TIME ZONE 'Asia/Kolkata')::date), 0.00, amount, 0.00 FROM event_expenses
  UNION ALL
  SELECT payment_date, 0.00, amount, 0.00 FROM worker_payments
  UNION ALL
  SELECT payment_date, 0.00, amount, 0.00 FROM serving_payments
),`

//go:embed analytics.sql
var analyticsSQL string

//go:embed workforce.sql
var workforceSQL string

//go:embed calendar.sql
var calendarSQL string

//go:embed upcoming.sql
var upcomingSQL string
