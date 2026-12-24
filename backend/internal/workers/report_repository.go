package workers

import (
	"context"
	"database/sql"
	"errors"
	"fmt"

	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/response"
)

// A single read-only snapshot covers existence checks, counts and page contents.
func (r *Repository) Report(ctx context.Context, q reportQuery) (any, error) {
	tx, err := r.db.BeginTx(ctx, &sql.TxOptions{Isolation: sql.LevelRepeatableRead, ReadOnly: true})
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	var worker *Worker
	if q.WorkerID != 0 {
		w, err := scanWorker(tx.QueryRowContext(ctx, `SELECT id,name,phone,default_role,address,active,created_at,updated_at FROM workers WHERE id=$1`, q.WorkerID))
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrWorkerNotFound
		}
		if err != nil {
			return nil, err
		}
		worker = &w
	}
	var result any
	switch q.Kind {
	case "serving":
		result, err = servingReport(ctx, tx, q)
	case "summary":
		summary := WorkforceSummary{reportRange: q.reportRange, Worker: worker}
		p := &summary.Earnings
		err = tx.QueryRowContext(ctx, ledgerSQL+`SELECT `+metricSQL+`,
    coalesce(sum(wage_cost) FILTER (WHERE selected),0.00),
    coalesce(sum(earned_wage) FILTER (WHERE event_date=$4::date),0.00),
    coalesce(sum(earned_wage) FILTER (WHERE date_trunc('week',event_date::timestamp)=date_trunc('week',$4::date::timestamp)),0.00),
    coalesce(sum(earned_wage) FILTER (WHERE date_trunc('month',event_date::timestamp)=date_trunc('month',$4::date::timestamp)),0.00),
    coalesce(sum(earned_wage) FILTER (WHERE date_trunc('year',event_date::timestamp)=date_trunc('year',$4::date::timestamp)),0.00),
    coalesce(sum(earned_wage),0.00),
    (SELECT count(*) FROM workers), (SELECT count(*) FROM workers WHERE active)
    FROM ledger l`, q.From, q.To, q.WorkerID, q.Today).Scan(append(metricFields(&summary.WageMetrics), &summary.WageCost, &p.Today, &p.Week, &p.Month, &p.Year, &p.Lifetime, &summary.Total, &summary.Active)...)
		summary.Inactive = summary.Total - summary.Active
		result = summary
	case "directory", "rankings", "outstanding":
		result, err = workerPage(ctx, tx, q)
	case "events":
		result, err = assignmentPage(ctx, tx, q)
	case "payments":
		result, err = paymentPage(ctx, tx, q)
	case "earnings":
		result, err = earnings(ctx, tx, q)
	default:
		return nil, ErrInvalidInput
	}
	if err != nil {
		return nil, err
	}
	return result, tx.Commit()
}

// Keep every assignment, even outside the event window. Its payments may be
// inside the cash window, and its balance contributes to all-time liability.
const ledgerSQL = `
 WITH payments AS (
   SELECT event_worker_id, sum(amount) paid,
          sum(amount) FILTER (WHERE ($1::date IS NULL OR payment_date BETWEEN $1 AND $2::date)) cash
   FROM worker_payments GROUP BY event_worker_id
 ), ledger AS (
   SELECT a.id,a.worker_id,a.event_id,e.event_date,a.agreed_wage,a.earned_wage,a.wage_cost,
          ($1 IS NULL OR e.event_date BETWEEN $1 AND $2) selected,
          (a.earned_wage IS NOT NULL AND e.event_date <= $4::date) worked,
          coalesce(p.paid,0.00) paid, p.cash,
          a.earned_wage - coalesce(p.paid,0.00) balance
   FROM current_event_workers a JOIN events e ON e.id=a.event_id
   LEFT JOIN payments p ON p.event_worker_id=a.id
   WHERE $3::bigint=0 OR a.worker_id=$3
 ) `

const metricSQL = `
 count(DISTINCT event_id) FILTER (WHERE selected) assigned_events,
 count(DISTINCT event_id) FILTER (WHERE selected AND worked) worked_events,
 count(l.id) FILTER (WHERE selected) assignments,
 count(earned_wage) FILTER (WHERE selected) confirmed_assignments,
 count(l.id) FILTER (WHERE selected AND earned_wage IS NULL) unconfirmed_assignments,
 count(DISTINCT worker_id) FILTER (WHERE selected) assigned_workers,
 count(DISTINCT worker_id) FILTER (WHERE selected AND worked) worked_workers,
 coalesce(sum(agreed_wage) FILTER (WHERE selected),0.00) agreed_wages,
 coalesce(sum(agreed_wage) FILTER (WHERE selected AND earned_wage IS NULL),0.00) unconfirmed_agreed_wages,
 coalesce(sum(earned_wage) FILTER (WHERE selected),0.00) earned_wages,
 coalesce(sum(paid) FILTER (WHERE selected),0.00) allocated_paid_amount,
 coalesce(sum(balance) FILTER (WHERE selected),0.00) outstanding_amount,
 coalesce(sum(cash),0.00) cash_paid_in_period,
 coalesce(sum(balance),0.00) all_time_outstanding_amount,
 coalesce(round(avg(earned_wage) FILTER (WHERE selected),2),0.00) average_earned_wage,
 coalesce(max(earned_wage) FILTER (WHERE selected),0.00) highest_earned_wage,
 count(*) FILTER (WHERE selected AND balance>0 AND paid=0) unpaid_assignments,
 count(*) FILTER (WHERE selected AND balance>0 AND paid>0) partial_assignments,
 min(event_date) FILTER (WHERE selected AND balance>0)::text oldest_outstanding_date`

func metricFields(m *WageMetrics) []any {
	return []any{&m.AssignedEvents, &m.WorkedEvents, &m.Assignments, &m.ConfirmedAssignments, &m.UnconfirmedAssignments,
		&m.AssignedWorkers, &m.WorkedWorkers, &m.AgreedWages, &m.UnconfirmedAgreed, &m.EarnedWages, &m.AllocatedPaid, &m.Outstanding,
		&m.CashPaid, &m.AllOutstanding, &m.Average, &m.Highest, &m.Unpaid, &m.Partial, &m.Oldest}
}

// Only fixed internal SQL fragments are used for ordering. Window count avoids
// a second aggregate except when requesting a page beyond the last row.
func readPage[T any](ctx context.Context, tx *sql.Tx, q reportQuery, query, order string, args []any, fields func(*T) []any) (ReportPage[T], error) {
	page := ReportPage[T]{reportRange: q.reportRange, Items: []T{}, Pagination: response.Pagination{Page: q.Page, PageSize: q.Size}}
	suffix := fmt.Sprintf(" ORDER BY %s LIMIT $%d OFFSET $%d", order, len(args)+1, len(args)+2)
	rows, err := tx.QueryContext(ctx, "SELECT results.*,count(*) OVER() FROM ("+query+") results"+suffix,
		append(args, q.Size, int64(q.Page-1)*int64(q.Size))...)
	if err != nil {
		return page, err
	}
	defer rows.Close()
	for rows.Next() {
		var item T
		if err := rows.Scan(append(fields(&item), &page.Pagination.Total)...); err != nil {
			return page, err
		}
		page.Items = append(page.Items, item)
	}
	if err := rows.Err(); err != nil {
		return page, err
	}
	if q.Page > 1 && len(page.Items) == 0 {
		err = tx.QueryRowContext(ctx, "SELECT count(*) FROM ("+query+") results", args...).Scan(&page.Pagination.Total)
	}
	page.Pagination.TotalPages = (page.Pagination.Total + q.Size - 1) / q.Size
	return page, err
}

func workerPage(ctx context.Context, tx *sql.Tx, q reportQuery) (ReportPage[WorkerRow], error) {
	metric := map[string]string{
		"earned": "earned_wages", "worked": "worked_events", "cash": "cash_paid_in_period",
		"allocated": "allocated_paid_amount", "outstanding": "outstanding_amount", "average": "average_earned_wage",
	}[q.Sort]
	order := "lower(name),id"
	if metric != "" {
		order = metric + " DESC," + order
	}
	if q.Kind == "directory" && q.Sort == "earned" {
		order = "earned_wages DESC, assignments DESC, latest_id DESC NULLS LAST, lower(name),id"
	}
	if q.Sort == "oldest" {
		order = "oldest_outstanding_date," + order
	}
	query := ledgerSQL + `, totals AS (
   SELECT w.id,w.name,w.phone,w.default_role,w.address,w.active,w.created_at,w.updated_at,max(l.id) latest_id,` + metricSQL + `
   FROM workers w LEFT JOIN ledger l ON l.worker_id=w.id
   WHERE $5::text='' OR strpos(lower(w.name),lower($5))>0 OR strpos(w.phone,$5)>0 OR strpos(lower(w.default_role),lower($5))>0
   GROUP BY w.id
 ) SELECT t.*,e.title,e.event_date::text,a.wage_cost::text
 FROM totals t LEFT JOIN current_event_workers a ON a.id=t.latest_id
 LEFT JOIN events e ON e.id=a.event_id WHERE true`
	switch q.Kind {
	case "rankings":
		if metric == "" {
			return ReportPage[WorkerRow]{}, ErrInvalidInput
		}
		query += " AND " + metric + ">0"
	case "outstanding":
		query += " AND outstanding_amount>0"
	default:
		query += map[string]string{"active": " AND active", "inactive": " AND NOT active", "earned": " AND earned_wages>0",
			"outstanding": " AND outstanding_amount>0", "unconfirmed": " AND unconfirmed_assignments>0"}[q.Filter]
	}
	page, err := readPage(ctx, tx, q, query, order, []any{q.From, q.To, q.WorkerID, q.Today, q.Search}, func(row *WorkerRow) []any {
		w := &row.Worker
		var latestID *int64
		fields := append([]any{&w.ID, &w.Name, &w.Phone, &w.DefaultRole, &w.Address, &w.Active, &w.CreatedAt, &w.UpdatedAt, &latestID}, metricFields(&row.WageMetrics)...)
		return append(fields, &row.LatestTitle, &row.LatestDate, &row.LatestCost)
	})
	if q.Kind == "rankings" {
		for i := range page.Items {
			page.Items[i].Rank = (q.Page-1)*q.Size + i + 1
		}
	}
	return page, err
}

func assignmentPage(ctx context.Context, tx *sql.Tx, q reportQuery) (ReportPage[AssignmentHistory], error) {
	query := `SELECT a.*,e.title,e.event_date::text AS event_date,e.venue,e.status,
   greatest(a.updated_at,(SELECT max(created_at) FROM worker_payments WHERE event_worker_id=a.id)) last_activity_at
   FROM (` + assignmentSelect + `) a JOIN events e ON e.id=a.event_id
   WHERE ($1::date IS NULL OR e.event_date BETWEEN $1 AND $2::date)
    AND ($3::bigint=0 OR a.worker_id=$3)
    AND ($4::text='all' OR ($4='unconfirmed' AND a.earned_wage IS NULL)
      OR ($4='outstanding' AND a.pending_amount::numeric>0))`
	order := "event_date DESC,id DESC"
	if q.Sort == "recent" {
		order = "last_activity_at DESC,id DESC"
	}
	return readPage(ctx, tx, q, query, order, []any{q.From, q.To, q.WorkerID, q.Filter}, func(a *AssignmentHistory) []any {
		return []any{&a.ID, &a.EventID, &a.WorkerID, &a.WorkerName, &a.WorkRole, &a.AgreedWage, &a.EarnedWage, &a.PaidAmount, &a.PendingAmount,
			&a.PaymentStatus, &a.Notes, &a.CreatedAt, &a.UpdatedAt, &a.Title, &a.Date, &a.Venue, &a.Status, &a.LastActivity}
	})
}

func paymentPage(ctx context.Context, tx *sql.Tx, q reportQuery) (ReportPage[PaymentHistory], error) {
	query := `SELECT p.id,p.event_worker_id,p.amount,p.payment_date::text,p.payment_method,p.payment_reference,
   p.request_id::text,coalesce(p.actor_id,p.recorded_by),p.created_at,e.id event_id,e.title
   FROM worker_payments p JOIN event_workers a ON a.id=p.event_worker_id JOIN events e ON e.id=a.event_id
   WHERE ($1::date IS NULL OR p.payment_date BETWEEN $1 AND $2::date) AND a.worker_id=$3`
	return readPage(ctx, tx, q, query, "payment_date DESC,id DESC", []any{q.From, q.To, q.WorkerID}, func(p *PaymentHistory) []any {
		return []any{&p.ID, &p.EventWorkerID, &p.Amount, &p.PaymentDate, &p.PaymentMethod, &p.PaymentReference, &p.RequestID, &p.RecordedBy, &p.CreatedAt, &p.EventID, &p.Title}
	})
}

// Aggregate each series on its own date axis before joining to the calendar.
func earnings(ctx context.Context, tx *sql.Tx, q reportQuery) (EarningsTrend, error) {
	out := EarningsTrend{reportRange: q.reportRange, Interval: "month", Items: []EarningsBucket{}}
	rows, err := tx.QueryContext(ctx, `
 WITH activity AS (
   SELECT e.event_date d,a.earned_wage earned,0.00 cash
   FROM current_event_workers a JOIN events e ON e.id=a.event_id
   WHERE ($3::bigint=0 OR a.worker_id=$3) AND a.earned_wage IS NOT NULL
   UNION ALL
   SELECT p.payment_date,0.00,p.amount FROM worker_payments p JOIN event_workers a ON a.id=p.event_worker_id
   WHERE $3=0 OR a.worker_id=$3
 ), selected AS (
   SELECT * FROM activity WHERE $1::date IS NULL OR d BETWEEN $1 AND $2::date
 ), bounds AS (
   SELECT coalesce($1,min(d)) lo,coalesce($2,max(d)) hi FROM selected
 ), scale AS (
   SELECT *,CASE WHEN hi-lo>1826 THEN 'year' WHEN $1 IS NULL OR hi-lo>61 THEN 'month' ELSE 'day' END unit FROM bounds
 ), series AS (
   SELECT unit,generate_series(date_trunc(unit,lo::timestamp),date_trunc(unit,hi::timestamp),('1 '||unit)::interval) bucket FROM scale
 ), totals AS (
   SELECT date_trunc(unit,d::timestamp) bucket,sum(earned) earned,sum(cash) cash FROM selected CROSS JOIN scale GROUP BY 1
 )
 SELECT unit,bucket::date::text,coalesce(earned,0.00),coalesce(cash,0.00)
 FROM series LEFT JOIN totals USING(bucket) ORDER BY bucket`, q.From, q.To, q.WorkerID)
	if err != nil {
		return out, err
	}
	defer rows.Close()
	for rows.Next() {
		var b EarningsBucket
		if err := rows.Scan(&out.Interval, &b.Start, &b.Earned, &b.Cash); err != nil {
			return out, err
		}
		out.Items = append(out.Items, b)
	}
	return out, rows.Err()
}
