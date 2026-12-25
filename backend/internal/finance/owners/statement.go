package owners

import (
	"database/sql"
	"encoding/json"
	"net/http"
	"strconv"
	"time"
)

func (h handler) statement(r *http.Request, _ int64) (any, error) {
	q := r.URL.Query()
	for k, v := range q {
		switch k {
		case "payer", "event_id", "offset", "from", "to", "mode":
		default:
			return nil, invalid
		}
		if len(v) != 1 || v[0] == "" {
			return nil, invalid
		}
	}
	payer, mode, from, to := q.Get("payer"), q.Get("mode"), q.Get("from"), q.Get("to")
	if payer != "" && !validPayer(payer) {
		return nil, invalid
	}
	if mode != "" && mode != "claims" && mode != "pending" && mode != "history" && mode != "events" {
		return nil, invalid
	}
	if from == "" && to == "" {
		from, to = "0001-01-01", "9999-12-31"
	} else {
		_, err := time.Parse(time.DateOnly, to)
		if !validDate(from) || err != nil || to < from || to > "9999-12-31" {
			return nil, invalid
		}
	}
	var event int64
	var offset int
	var err error
	if q.Has("event_id") {
		event, err = strconv.ParseInt(q.Get("event_id"), 10, 64)
		if err != nil || event <= 0 {
			return nil, invalid
		}
	}
	if q.Has("offset") {
		offset, err = strconv.Atoi(q.Get("offset"))
		if err != nil || offset < 0 || offset > 1000000 {
			return nil, invalid
		}
	}
	ctx := r.Context()
	tx, err := h.db.BeginTx(ctx, &sql.TxOptions{Isolation: sql.LevelRepeatableRead, ReadOnly: true})
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	if event != 0 {
		var id int64
		if err = tx.QueryRowContext(ctx, "SELECT id FROM events WHERE id=$1", event).Scan(&id); err != nil {
			return nil, err
		}
	}
	var summary, rows json.RawMessage
	err = tx.QueryRowContext(ctx, summarySQL, payer, event, from, to).Scan(&summary)
	if err != nil {
		return nil, err
	}
	query := activitySQL
	if mode == "events" {
		query = eventsSQL
	}
	err = tx.QueryRowContext(ctx, query, payer, event, from, to, mode, offset).Scan(&rows)
	if err != nil {
		return nil, err
	}
	return map[string]any{"summary": summary, "page": rows}, tx.Commit()
}

// Historical balances use signed movements by effective date. The amount
// allocated today is deliberately never subtracted from an earlier closing.
const ledgerSQL = `WITH ledger AS (
    SELECT l.*,c.payer,c.event_id,c.expense_id,c.worker_payment_id,c.serving_payment_id,
        c.amount-c.allocated remaining
    FROM owner_ledger l JOIN owner_claims c ON c.id=l.claim_id
    WHERE ($1='' OR c.payer=$1) AND ($2::bigint=0 OR c.event_id=$2)
)`
const summarySQL = ledgerSQL + `, totals AS (
    SELECT coalesce(payer,'all') payer,
        coalesce(sum(spent-received) FILTER(WHERE activity_date<$3),0.00)::text opening,
        coalesce(sum(spent) FILTER(WHERE activity_date BETWEEN $3 AND $4),0.00)::text spent,
        coalesce(sum(spent) FILTER(WHERE activity_date BETWEEN $3 AND $4 AND expense_id IS NOT NULL),0.00)::text manual,
        coalesce(sum(spent) FILTER(WHERE activity_date BETWEEN $3 AND $4 AND expense_id IS NULL),0.00)::text workforce,
        coalesce(sum(received) FILTER(WHERE activity_date BETWEEN $3 AND $4),0.00)::text received,
        coalesce(sum(spent-received) FILTER(WHERE activity_date<=$4),0.00)::text closing,
        coalesce(sum(spent-received),0.00)::text current,
        count(*) revision
    FROM ledger GROUP BY GROUPING SETS ((payer),())
), unknown AS (
    SELECT coalesce(sum(amount),0.00) amount FROM event_expenses
    WHERE $1='' AND payer IS NULL AND ($2=0 OR event_id=$2)
      AND coalesce(expense_date,(created_at AT TIME ZONE 'Asia/Kolkata')::date) BETWEEN $3 AND $4
)
SELECT to_jsonb(t) || jsonb_build_object(
    'unclassified', u.amount::text,
    'total_manual',(t.manual::numeric+u.amount)::text,
    'people',coalesce((SELECT jsonb_agg(p ORDER BY p.payer) FROM totals p WHERE payer<>'all'),'[]'))
FROM totals t CROSS JOIN unknown u WHERE t.payer='all'`

const pageSQL = `
SELECT jsonb_build_object('total',(SELECT count(*) FROM selected),
    'rows',coalesce((SELECT jsonb_agg(items) FROM items),'[]'))`

const activitySQL = ledgerSQL + `, selected AS (
    SELECT * FROM ledger
    WHERE CASE $5::text
        WHEN 'pending' THEN kind='claim' AND remaining>0 AND activity_date<=$4
        WHEN 'history' THEN kind<>'claim' AND activity_date BETWEEN $3 AND $4
        WHEN 'claims' THEN kind='claim' AND activity_date BETWEEN $3 AND $4
        ELSE activity_date BETWEEN $3 AND $4 END
), items AS (
    SELECT l.claim_id,l.activity_date,l.kind,l.payer,l.event_id,e.title,l.expense_id,
      l.worker_payment_id,l.serving_payment_id,l.settlement_id,rev.settlement_id IS NOT NULL reversed,
      (SELECT sum(a.amount)::text FROM owner_allocations a WHERE a.settlement_id=l.settlement_id) settlement_total,
      l.spent::text,l.received::text,l.remaining::text,l.payment_method,l.payment_reference,
      l.created_at,l.recorded_by,x.classified_by,x.classified_at,coalesce(x.description,'') description,
      x.id IS NOT NULL AND x.expense_date IS NULL inferred_date
    FROM selected l JOIN events e ON e.id=l.event_id
    LEFT JOIN event_expenses x ON x.id=l.expense_id
    LEFT JOIN owner_reversals rev ON rev.settlement_id=l.settlement_id
    ORDER BY l.activity_date DESC,l.created_at DESC,l.claim_id DESC,l.kind,l.settlement_id
    LIMIT 100 OFFSET $6
)` + pageSQL

const eventsSQL = ledgerSQL + `, selected AS (
    SELECT event_id,sum(spent)::text spent,sum(received)::text received,
        sum(spent-received)::text net
    FROM ledger WHERE activity_date BETWEEN $3 AND $4 AND $5::text='events' GROUP BY event_id
), items AS (
    SELECT s.*,e.title,e.event_date FROM selected s JOIN events e ON s.event_id=e.id
    ORDER BY e.event_date DESC,e.id DESC LIMIT 100 OFFSET $6
)` + pageSQL
