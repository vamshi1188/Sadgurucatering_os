package workers

import (
	"context"
	"database/sql"
	"errors"
)

// assignmentSelect is the shared query used to retrieve
// event assignments and calculate worker payment balances.
const assignmentSelect = `
	SELECT
		ew.id,
		ew.event_id,
		ew.worker_id,
		w.name AS worker_name,
		ew.work_role,
		ew.agreed_wage::text AS agreed_wage,
		ew.earned_wage::text AS earned_wage,
		p.paid_amount::text AS paid_amount,
		CASE
			WHEN ew.earned_wage IS NULL THEN NULL
			ELSE (ew.earned_wage - p.paid_amount)::text
		END AS pending_amount,
		CASE
			WHEN ew.earned_wage IS NULL THEN 'not_confirmed'
			WHEN p.paid_amount >= ew.earned_wage THEN 'paid'
			WHEN p.paid_amount = 0 THEN 'unpaid'
			ELSE 'partial'
		END AS payment_status,
		ew.notes,
		ew.created_at,
		ew.updated_at
	FROM current_event_workers ew
	INNER JOIN workers w ON w.id = ew.worker_id
	CROSS JOIN LATERAL (
		SELECT COALESCE(SUM(amount), 0.00) AS paid_amount
		FROM worker_payments
		WHERE event_worker_id = ew.id
	) p
`

// scanEventWorker converts a database row into an assignment.
func scanEventWorker(row scanner) (EventWorker, error) {
	var worker EventWorker

	err := row.Scan(
		&worker.ID,
		&worker.EventID,
		&worker.WorkerID,
		&worker.WorkerName,
		&worker.WorkRole,
		&worker.AgreedWage,
		&worker.EarnedWage,
		&worker.PaidAmount,
		&worker.PendingAmount,
		&worker.PaymentStatus,
		&worker.Notes,
		&worker.CreatedAt,
		&worker.UpdatedAt,
	)

	return worker, err
}

// assignmentQueryer supports both database connections
// and database transactions.
type assignmentQueryer interface {
	QueryRowContext(
		ctx context.Context,
		query string,
		args ...any,
	) *sql.Row
}

func getEventWorker(
	ctx context.Context,
	q assignmentQueryer,
	id int64,
) (EventWorker, error) {
	worker, err := scanEventWorker(q.QueryRowContext(
		ctx,
		assignmentSelect+` WHERE ew.id = $1`,
		id,
	))

	if errors.Is(err, sql.ErrNoRows) {
		return EventWorker{}, ErrAssignmentNotFound
	}

	return worker, err
}

// GetEventWorkerByID retrieves an individual assignment.
func (r *Repository) GetEventWorkerByID(
	ctx context.Context,
	id int64,
) (EventWorker, error) {
	return getEventWorker(ctx, r.db, id)
}

// AssignWorker adds an active worker to an existing event.
func (r *Repository) AssignWorker(
	ctx context.Context,
	eventID int64,
	workerID int64,
	workRole string,
	agreedWage string,
	notes *string,
) (EventWorker, error) {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return EventWorker{}, err
	}
	defer tx.Rollback()

	// Ensure that the event exists and cannot be
	// deleted while the assignment is being created.
	var existingEventID int64

	err = tx.QueryRowContext(ctx, `
		SELECT id
		FROM events
		WHERE id = $1
		FOR KEY SHARE
	`, eventID).Scan(&existingEventID)

	if errors.Is(err, sql.ErrNoRows) {
		return EventWorker{}, ErrEventNotFound
	}
	if err != nil {
		return EventWorker{}, err
	}

	// Prevent concurrent worker deactivation
	// while creating the assignment.
	var active bool

	err = tx.QueryRowContext(ctx, `
		SELECT active
		FROM workers
		WHERE id = $1
		FOR SHARE
	`, workerID).Scan(&active)

	if errors.Is(err, sql.ErrNoRows) {
		return EventWorker{}, ErrWorkerNotFound
	}
	if err != nil {
		return EventWorker{}, err
	}
	if !active {
		return EventWorker{}, ErrInactiveWorker
	}

	var assignmentID int64

	err = tx.QueryRowContext(ctx, `
		INSERT INTO event_workers (
			event_id,
			worker_id,
			work_role,
			agreed_wage,
			notes
		)
		VALUES ($1, $2, $3, $4::numeric, $5)
		ON CONFLICT (event_id, worker_id) WHERE removed_at IS NULL
		DO NOTHING
		RETURNING id
	`,
		eventID,
		workerID,
		workRole,
		agreedWage,
		notes,
	).Scan(&assignmentID)

	if errors.Is(err, sql.ErrNoRows) {
		return EventWorker{}, ErrDuplicateAssignment
	}
	if err != nil {
		return EventWorker{}, err
	}

	worker, err := getEventWorker(ctx, tx, assignmentID)
	if err != nil {
		return EventWorker{}, err
	}

	if err := tx.Commit(); err != nil {
		return EventWorker{}, err
	}

	return worker, nil
}

// lockAssignment serializes wage changes and payment
// transactions for the same worker assignment.
func lockAssignment(
	ctx context.Context,
	tx *sql.Tx,
	assignmentID int64,
) error {
	var id int64

	err := tx.QueryRowContext(ctx, `
		SELECT id
		FROM current_event_workers
		WHERE id = $1
		FOR UPDATE
	`, assignmentID).Scan(&id)

	if errors.Is(err, sql.ErrNoRows) {
		return ErrAssignmentNotFound
	}

	return err
}

// UpdateEventWorker updates assignment details and wages.
// Earned wages cannot be reduced below existing payments.
func (r *Repository) UpdateEventWorker(
	ctx context.Context,
	assignmentID int64,
	workRole string,
	agreedWage string,
	earnedWage *string,
	notes *string,
) (EventWorker, error) {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return EventWorker{}, err
	}
	defer tx.Rollback()

	if err := lockAssignment(ctx, tx, assignmentID); err != nil {
		return EventWorker{}, err
	}

	var id int64

	err = tx.QueryRowContext(ctx, `
		UPDATE event_workers
		SET
			work_role = $2,
			agreed_wage = $3::numeric,
			earned_wage = $4::numeric,
			notes = $5,
			updated_at = NOW()
		WHERE id = $1
			AND ($4::numeric IS NOT NULL OR earned_wage IS NULL)
			AND COALESCE($4::numeric, 0) >= (
				SELECT COALESCE(SUM(amount), 0)
				FROM worker_payments
				WHERE event_worker_id = $1
			)
		RETURNING id
	`,
		assignmentID,
		workRole,
		agreedWage,
		earnedWage,
		notes,
	).Scan(&id)

	if errors.Is(err, sql.ErrNoRows) {
		if earnedWage == nil {
			return EventWorker{}, ErrAssignmentLocked
		}
		return EventWorker{}, ErrWageBelowPaid
	}
	if err != nil {
		return EventWorker{}, err
	}

	worker, err := getEventWorker(ctx, tx, id)
	if err != nil {
		return EventWorker{}, err
	}

	if err := tx.Commit(); err != nil {
		return EventWorker{}, err
	}

	return worker, nil
}

// GetEventWorkerSummary returns all workers assigned to
// an event together with their consolidated wage totals.
func (r *Repository) GetEventWorkerSummary(
	ctx context.Context,
	eventID int64,
) (EventWorkerSummary, error) {
	summary := EventWorkerSummary{
		EventID: eventID,
		Workers: make([]EventWorker, 0),
	}

	// Use a consistent database snapshot so the totals
	// and individual assignments cannot disagree.
	tx, err := r.db.BeginTx(ctx, &sql.TxOptions{
		Isolation: sql.LevelRepeatableRead,
		ReadOnly:  true,
	})
	if err != nil {
		return EventWorkerSummary{}, err
	}
	defer tx.Rollback()

	var exists bool

	err = tx.QueryRowContext(ctx, `
		SELECT EXISTS (
			SELECT 1 FROM events WHERE id = $1
		)
	`, eventID).Scan(&exists)

	if err != nil {
		return EventWorkerSummary{}, err
	}
	if !exists {
		return EventWorkerSummary{}, ErrEventNotFound
	}

	err = tx.QueryRowContext(ctx, `
		WITH assignments AS (
	`+assignmentSelect+`
			WHERE ew.event_id = $1
		)
		SELECT
			COUNT(*),
			COALESCE(
				SUM(agreed_wage::numeric), 0.00
			)::text,
			COALESCE(
				SUM(earned_wage::numeric), 0.00
			)::text,
			COALESCE(
				SUM(paid_amount::numeric), 0.00
			)::text,
			COALESCE(
				SUM(pending_amount::numeric), 0.00
			)::text,
			COUNT(*) FILTER (
				WHERE payment_status = 'not_confirmed'
			),
			COUNT(*) FILTER (
				WHERE payment_status = 'unpaid'
			),
			COUNT(*) FILTER (
				WHERE payment_status = 'partial'
			),
			COUNT(*) FILTER (
				WHERE payment_status = 'paid'
			)
		FROM assignments
	`, eventID).Scan(
		&summary.TotalWorkers,
		&summary.TotalAgreedWages,
		&summary.TotalEarnedWages,
		&summary.TotalPaid,
		&summary.TotalPending,
		&summary.UnconfirmedWorkers,
		&summary.UnpaidWorkers,
		&summary.PartiallyPaidWorkers,
		&summary.FullyPaidWorkers,
	)

	if err != nil {
		return EventWorkerSummary{}, err
	}

	rows, err := tx.QueryContext(
		ctx,
		assignmentSelect+`
			WHERE ew.event_id = $1
			ORDER BY LOWER(w.name), ew.id
		`,
		eventID,
	)
	if err != nil {
		return EventWorkerSummary{}, err
	}
	defer rows.Close()

	for rows.Next() {
		worker, err := scanEventWorker(rows)
		if err != nil {
			return EventWorkerSummary{}, err
		}

		summary.Workers = append(summary.Workers, worker)
	}

	if err := rows.Err(); err != nil {
		return EventWorkerSummary{}, err
	}

	if err := rows.Close(); err != nil {
		return EventWorkerSummary{}, err
	}

	if err := tx.Commit(); err != nil {
		return EventWorkerSummary{}, err
	}

	return summary, nil
}

// RemoveAssignment uses the same lock as wage confirmation and payment. The
// second statement sees any payment committed while waiting for that lock.
func (r *Repository) RemoveAssignment(ctx context.Context, id int64) error {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if err := lockAssignment(ctx, tx, id); err != nil {
		return err
	}
	result, err := tx.ExecContext(ctx, `
 UPDATE event_workers SET removed_at=now(),updated_at=now()
 WHERE id=$1 AND earned_wage IS NULL AND NOT EXISTS (SELECT FROM worker_payments WHERE event_worker_id=$1)`, id)
	if err != nil {
		return err
	}
	n, err := result.RowsAffected()
	if err != nil {
		return err
	}
	if n == 0 {
		return ErrAssignmentLocked
	}
	return tx.Commit()
}
