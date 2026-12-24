package workers

import (
	"context"
	"database/sql"
)

type servingRow struct {
	servingGroup
	Title string `json:"event_title"`
	Date  string `json:"event_date"`
}
type servingTrend struct {
	Start     string `json:"start"`
	Confirmed string `json:"confirmed"`
	Estimated string `json:"estimated"`
}
type servingStats struct {
	ReportPage[servingRow]
	Events      int            `json:"events"`
	Assignments int            `json:"assignments"`
	Unconfirmed int            `json:"unconfirmed"`
	Confirmed   string         `json:"confirmed"`
	Estimated   string         `json:"estimated"`
	Paid        string         `json:"allocated"`
	Outstanding string         `json:"outstanding"`
	Cash        string         `json:"paid_in_period"`
	Average     *string        `json:"average"`
	Interval    string         `json:"interval"`
	Trend       []servingTrend `json:"trend"`
}

const servingLedger = `
 FROM serving_groups g JOIN events e ON e.id=g.event_id
 CROSS JOIN LATERAL (SELECT coalesce(sum(amount),0.00) paid FROM serving_payments WHERE group_id=g.id) p
 WHERE ($1::date IS NULL OR e.event_date BETWEEN $1 AND $2::date)`

func servingReport(ctx context.Context, tx *sql.Tx, q reportQuery) (servingStats, error) {
	out := servingStats{Trend: []servingTrend{}}
	err := tx.QueryRowContext(ctx, `
 SELECT count(*),coalesce(sum(headcount),0),coalesce(sum(headcount) FILTER(WHERE confirmed_at IS NULL),0),
    coalesce(sum(wage_cost) FILTER(WHERE confirmed_at IS NOT NULL),0.00),
    coalesce(sum(wage_cost) FILTER(WHERE confirmed_at IS NULL),0.00),
    coalesce(sum(paid),0.00),coalesce(sum(wage_cost-paid) FILTER(WHERE confirmed_at IS NOT NULL),0.00),
    (SELECT coalesce(sum(amount),0.00) FROM serving_payments WHERE $1::date IS NULL OR payment_date BETWEEN $1 AND $2::date),
    round(sum(wage_cost)/nullif(sum(headcount),0),2)`+servingLedger, q.From, q.To).Scan(&out.Events, &out.Assignments, &out.Unconfirmed,
		&out.Confirmed, &out.Estimated, &out.Paid, &out.Outstanding, &out.Cash, &out.Average)
	if err != nil {
		return out, err
	}
	order := map[string]string{
		"date": "event_date DESC", "headcount": "headcount DESC", "wages": "wage_cost DESC",
		"outstanding": "pending DESC NULLS LAST", "rate": "wage_per_person DESC",
	}[q.Sort]
	if order == "" {
		return out, ErrInvalidInput
	}
	out.ReportPage, err = readPage(ctx, tx, q, `SELECT `+servingColumns+`,p.paid,
   CASE WHEN g.confirmed_at IS NOT NULL THEN g.wage_cost-p.paid END pending,e.title,e.event_date::text event_date`+servingLedger, order+",id DESC",
		[]any{q.From, q.To}, func(row *servingRow) []any { return append(row.fields(), &row.Title, &row.Date) })
	if err != nil || out.Events == 0 {
		return out, err
	}
	// Only buckets with assignments are emitted. The scale is determined by the
	// entire period, independent of pagination or event ranking.
	rows, err := tx.QueryContext(ctx, `WITH selected AS (
  SELECT event_date d,wage_cost,confirmed_at FROM serving_groups g JOIN events e ON e.id=g.event_id
  WHERE $1::date IS NULL OR event_date BETWEEN $1 AND $2::date
 ), bounds AS (SELECT coalesce($2,max(d))-coalesce($1,min(d)) span FROM selected),
 scale AS (SELECT CASE WHEN span>1826 THEN 'year' WHEN span>61 THEN 'month' ELSE 'day' END unit FROM bounds)
 SELECT unit,date_trunc(unit,d::timestamp)::date::text,
   coalesce(sum(wage_cost) FILTER(WHERE confirmed_at IS NOT NULL),0.00),
   coalesce(sum(wage_cost) FILTER(WHERE confirmed_at IS NULL),0.00)
 FROM selected CROSS JOIN scale GROUP BY 1,2 ORDER BY 2`, q.From, q.To)
	if err != nil {
		return out, err
	}
	defer rows.Close()
	for rows.Next() {
		var point servingTrend
		if err := rows.Scan(&out.Interval, &point.Start, &point.Confirmed, &point.Estimated); err != nil {
			return out, err
		}
		out.Trend = append(out.Trend, point)
	}
	return out, rows.Err()
}
