package workers

import (
	"context"
	"database/sql"
	"errors"
)

const servingColumns = `g.id,g.event_id,g.version,g.headcount,g.wage_per_person,g.wage_cost,g.confirmed_at IS NOT NULL`

func (s *servingGroup) fields() []any {
	return []any{&s.ID, &s.EventID, &s.Version, &s.Headcount, &s.Rate, &s.Cost, &s.Confirmed, &s.Paid, &s.Pending}
}

func (r *Repository) servingEvent(ctx context.Context, eventID int64) (servingEvent, error) {
	var group servingGroup
	var eventExists bool
	err := r.db.QueryRowContext(ctx, `SELECT `+servingColumns+`,p.paid,
  CASE WHEN g.confirmed_at IS NOT NULL THEN g.wage_cost-p.paid END
  FROM serving_groups g
  CROSS JOIN LATERAL (SELECT coalesce(sum(amount),0.00) paid FROM serving_payments WHERE group_id=g.id) p
  WHERE g.event_id=$1`, eventID).Scan(group.fields()...)
	if errors.Is(err, sql.ErrNoRows) {
		err = r.db.QueryRowContext(ctx, "SELECT EXISTS(SELECT FROM events WHERE id=$1)", eventID).Scan(&eventExists)
		if err == nil && !eventExists {
			err = ErrEventNotFound
		}
		return servingEvent{}, err
	}
	return servingEvent{Group: &group}, err
}

func (r *Repository) saveServing(ctx context.Context, id, actor int64, input servingInput) (servingGroup, error) {
	var group servingGroup
	query := `UPDATE serving_groups g SET headcount=$2,wage_per_person=$3,actor_id=$4,version=version+1,updated_at=clock_timestamp()
          WHERE id=$1 AND version=$5 AND confirmed_at IS NULL`
	args := []any{id, input.Headcount, input.Rate, actor, input.Version}
	if input.Version == 0 {
		query = `INSERT INTO serving_groups AS g(event_id,headcount,wage_per_person,actor_id)
         VALUES ($1,$2,$3,$4) ON CONFLICT (event_id) DO NOTHING`
		args = args[:4]
	}
	err := r.db.QueryRowContext(ctx, query+" RETURNING "+servingColumns+",0.00,NULL", args...).Scan(group.fields()...)
	if errors.Is(err, sql.ErrNoRows) {
		err = errGroupChanged
	}
	var pgErr interface{ SQLState() string }
	if errors.As(err, &pgErr) && pgErr.SQLState() == "23503" {
		err = ErrEventNotFound
	}
	return group, err
}

func (r *Repository) confirmServing(ctx context.Context, id, actor, version int64) (servingGroup, error) {
	var group servingGroup
	err := r.db.QueryRowContext(ctx, `
 UPDATE serving_groups g SET confirmed_at=now(),actor_id=$2,version=version+1,updated_at=clock_timestamp()
 WHERE id=$1 AND version=$3 AND confirmed_at IS NULL
 RETURNING `+servingColumns+`,0.00,wage_cost`, id, actor, version).Scan(group.fields()...)
	if errors.Is(err, sql.ErrNoRows) {
		err = errGroupChanged
	}
	return group, err
}

const servingPaymentColumns = `id,group_id,amount,payment_date::text,payment_method,payment_reference,request_id::text,recorded_by,created_at,payer`

func servingPaymentFields(p *WorkerPayment) []any {
	return []any{&p.ID, &p.GroupID, &p.Amount, &p.PaymentDate, &p.PaymentMethod, &p.PaymentReference, &p.RequestID, &p.RecordedBy, &p.CreatedAt, &p.Payer}
}

// The balance query needs a fresh snapshot after acquiring the group lock.
// A retry must return the original payment even if the balance is now zero.
func (r *Repository) payServing(ctx context.Context, id int64, input RecordPaymentInput, actor int64) (WorkerPayment, error) {
	var p WorkerPayment
	tx, err := r.db.BeginTx(ctx, &sql.TxOptions{Isolation: sql.LevelReadCommitted})
	if err != nil {
		return p, err
	}
	defer tx.Rollback()
	var confirmed bool
	err = tx.QueryRowContext(ctx, "SELECT confirmed_at IS NOT NULL FROM serving_groups WHERE id=$1 FOR UPDATE", id).Scan(&confirmed)
	if errors.Is(err, sql.ErrNoRows) {
		return p, ErrAssignmentNotFound
	}
	if err != nil {
		return p, err
	}
	params := []any{id, input.Amount, input.PaymentDate, input.PaymentMethod, input.PaymentReference, input.RequestID, actor, input.Payer}
	var matches bool
	err = tx.QueryRowContext(ctx, `SELECT `+servingPaymentColumns+`,
   group_id=$1 AND amount=$2::numeric AND payment_date=$3::date AND payment_method=$4
   AND payment_reference IS NOT DISTINCT FROM $5::text AND recorded_by=$7
   AND payer IS NOT DISTINCT FROM $8::text
   FROM serving_payments WHERE request_id=$6`, params...).Scan(append(servingPaymentFields(&p), &matches)...)
	if err == nil {
		if !matches {
			return WorkerPayment{}, ErrPaymentConflict
		}
		return p, tx.Commit()
	}
	if !errors.Is(err, sql.ErrNoRows) {
		return p, err
	}
	if !confirmed {
		return p, ErrWageNotConfirmed
	}
	var within bool
	err = tx.QueryRowContext(ctx, `SELECT wage_cost >= $2::numeric +
   (SELECT coalesce(sum(amount),0) FROM serving_payments WHERE group_id=$1)
   FROM serving_groups WHERE id=$1`, id, input.Amount).Scan(&within)
	if err != nil {
		return p, err
	}
	if !within {
		return p, ErrOverpayment
	}
	err = tx.QueryRowContext(ctx, `INSERT INTO serving_payments
   (group_id,amount,payment_date,payment_method,payment_reference,request_id,recorded_by,payer)
   VALUES ($1,$2,$3,$4,$5,$6,$7,$8)
   ON CONFLICT (request_id) DO NOTHING RETURNING `+servingPaymentColumns, params...).Scan(servingPaymentFields(&p)...)
	if errors.Is(err, sql.ErrNoRows) {
		return WorkerPayment{}, ErrPaymentConflict
	}
	if err != nil {
		return p, err
	}
	return p, tx.Commit()
}

func (r *Repository) servingPayments(ctx context.Context, id int64, q reportQuery, request *string, owner bool) (ReportPage[PaymentHistory], error) {
	var page ReportPage[PaymentHistory]
	tx, err := r.db.BeginTx(ctx, &sql.TxOptions{Isolation: sql.LevelRepeatableRead, ReadOnly: true})
	if err != nil {
		return page, err
	}
	defer tx.Rollback()
	if id != 0 {
		var exists bool
		err = tx.QueryRowContext(ctx, "SELECT EXISTS(SELECT FROM serving_groups WHERE id=$1)", id).Scan(&exists)
		if err != nil {
			return page, err
		}
		if !exists {
			return page, ErrAssignmentNotFound
		}
	}
	page, err = readPage(ctx, tx, q, `
  SELECT p.id,p.group_id,p.amount,p.payment_date::text,p.payment_method,p.payment_reference,p.request_id::text,
         p.recorded_by,p.created_at,CASE WHEN $5 THEN p.payer END,g.event_id,e.title
  FROM serving_payments p JOIN serving_groups g ON p.group_id=g.id JOIN events e ON e.id=g.event_id
  WHERE ($1::date IS NULL OR payment_date BETWEEN $1 AND $2::date)
    AND ($3::bigint=0 OR g.id=$3) AND ($4::uuid IS NULL OR request_id=$4)`,
		"payment_date DESC,id DESC", []any{q.From, q.To, id, request, owner},
		func(p *PaymentHistory) []any {
			return append(servingPaymentFields(&p.WorkerPayment), &p.EventID, &p.Title)
		})
	if err != nil {
		return page, err
	}
	return page, tx.Commit()
}
