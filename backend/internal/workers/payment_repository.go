package workers

import (
	"context"
	"database/sql"
	"errors"
)

// paymentColumns contains the common worker payment fields.
const paymentColumns = `
	id,
	event_worker_id,
	amount::text,
	payment_date::text,
	payment_method,
	payment_reference,
	request_id::text,
	coalesce(actor_id,recorded_by),
	created_at, payer
`

// scanWorkerPayment converts a database row into
// a WorkerPayment model.
func scanWorkerPayment(row scanner) (WorkerPayment, error) {
	var payment WorkerPayment

	err := row.Scan(
		&payment.ID,
		&payment.EventWorkerID,
		&payment.Amount,
		&payment.PaymentDate,
		&payment.PaymentMethod,
		&payment.PaymentReference,
		&payment.RequestID,
		&payment.RecordedBy,
		&payment.CreatedAt, &payment.Payer,
	)

	return payment, err
}

// findPaymentRequest checks whether a payment request
// has already been processed.
//
// Identical requests return the original payment.
// Reusing a request ID with different payment details
// returns ErrPaymentConflict.
func findPaymentRequest(
	ctx context.Context,
	tx *sql.Tx,
	assignmentID int64,
	amount string,
	paymentDate string,
	method PaymentMethod,
	reference *string,
	requestID string, recordedBy int64, payer *string,
) (WorkerPayment, bool, error) {
	var paymentID int64
	var matches bool

	err := tx.QueryRowContext(ctx, `
		SELECT
			id,
			(
				event_worker_id = $2
				AND amount = $3::numeric
				AND payment_date = $4::date
				AND payment_method = $5
				AND payment_reference
					IS NOT DISTINCT FROM $6::text
                AND payer IS NOT DISTINCT FROM $7::text
                AND COALESCE(actor_id,recorded_by) IS NOT DISTINCT FROM $8::bigint
			)
		FROM worker_payments
		WHERE request_id = $1::uuid
	`,
		requestID,
		assignmentID,
		amount,
		paymentDate,
		method,
		reference, payer, recordedBy,
	).Scan(&paymentID, &matches)

	if errors.Is(err, sql.ErrNoRows) {
		return WorkerPayment{}, false, nil
	}

	if err != nil {
		return WorkerPayment{}, false, err
	}

	if !matches {
		return WorkerPayment{}, true, ErrPaymentConflict
	}

	payment, err := scanWorkerPayment(tx.QueryRowContext(
		ctx,
		`SELECT `+paymentColumns+`
		 FROM worker_payments
		 WHERE id = $1`,
		paymentID,
	))

	return payment, true, err
}

// RecordPayment records a full or partial wage payment.
//
// The assignment is locked before checking its balance
// to prevent concurrent requests from causing overpayment.
func (r *Repository) RecordPayment(
	ctx context.Context,
	assignmentID int64,
	amount string,
	paymentDate string,
	method PaymentMethod,
	reference *string,
	requestID string,
	recordedBy int64, payer *string,
) (WorkerPayment, error) {
	if assignmentID <= 0 || recordedBy <= 0 {
		return WorkerPayment{}, ErrInvalidInput
	}

	if !method.Valid() {
		return WorkerPayment{}, ErrInvalidInput
	}

	tx, err := r.db.BeginTx(ctx, &sql.TxOptions{
		Isolation: sql.LevelReadCommitted,
	})
	if err != nil {
		return WorkerPayment{}, err
	}
	defer tx.Rollback()

	// Use the same assignment lock as wage updates.
	if err := lockAssignment(
		ctx,
		tx,
		assignmentID,
	); err != nil {
		return WorkerPayment{}, err
	}

	// Check whether this request was already processed.
	// This must happen before checking pending wages.
	existing, found, err := findPaymentRequest(
		ctx,
		tx,
		assignmentID,
		amount,
		paymentDate,
		method,
		reference,
		requestID, recordedBy, payer,
	)
	if err != nil {
		return WorkerPayment{}, err
	}

	if found {
		if err := tx.Commit(); err != nil {
			return WorkerPayment{}, err
		}

		return existing, nil
	}

	var validAmount bool
	var wageConfirmed bool
	var withinBalance bool

	// Calculate payment eligibility using PostgreSQL
	// numeric arithmetic rather than floating-point values.
	err = tx.QueryRowContext(ctx, `
		SELECT
			(
				$2::numeric > 0
				AND $2::numeric <= 9999999999.99
				AND $2::numeric = TRUNC($2::numeric, 2)
			),
			ew.earned_wage IS NOT NULL,
			COALESCE(
				$2::numeric <= (
					ew.earned_wage - (
						SELECT COALESCE(SUM(amount), 0)
						FROM worker_payments
						WHERE event_worker_id = ew.id
					)
				),
				FALSE
			)
		FROM current_event_workers ew
		WHERE ew.id = $1
	`,
		assignmentID,
		amount,
	).Scan(
		&validAmount,
		&wageConfirmed,
		&withinBalance,
	)

	if errors.Is(err, sql.ErrNoRows) {
		return WorkerPayment{}, ErrAssignmentNotFound
	}
	if err != nil {
		return WorkerPayment{}, err
	}

	if !validAmount {
		return WorkerPayment{}, ErrInvalidAmount
	}

	if !wageConfirmed {
		return WorkerPayment{}, ErrWageNotConfirmed
	}

	if !withinBalance {
		return WorkerPayment{}, ErrOverpayment
	}

	// Store the payment transaction.
	payment, err := scanWorkerPayment(tx.QueryRowContext(
		ctx,
		`
		INSERT INTO worker_payments (
			event_worker_id,
			amount,
			payment_date,
			payment_method,
			payment_reference,
			request_id,
			recorded_by, actor_id,payer
		)
		VALUES (
			$1,
			$2::numeric,
			$3::date,
			$4,
			$5,
			$6::uuid,
			$7,$7,$8
		)
		ON CONFLICT (request_id)
		DO NOTHING
		RETURNING `+paymentColumns,
		assignmentID,
		amount,
		paymentDate,
		method,
		reference,
		requestID,
		recordedBy, payer,
	))

	// Handle a concurrent request using the same request ID.
	if errors.Is(err, sql.ErrNoRows) {
		payment, found, err = findPaymentRequest(
			ctx,
			tx,
			assignmentID,
			amount,
			paymentDate,
			method,
			reference,
			requestID, recordedBy, payer,
		)

		if err != nil {
			return WorkerPayment{}, err
		}

		if !found {
			return WorkerPayment{}, ErrPaymentConflict
		}
	} else if err != nil {
		return WorkerPayment{}, err
	}

	if err := tx.Commit(); err != nil {
		return WorkerPayment{}, err
	}

	return payment, nil
}

// ListWorkerPayments retrieves the complete payment
// history for an individual event assignment.
func (r *Repository) ListWorkerPayments(
	ctx context.Context,
	assignmentID int64,
) ([]WorkerPayment, error) {
	tx, err := r.db.BeginTx(ctx, &sql.TxOptions{
		Isolation: sql.LevelRepeatableRead,
		ReadOnly:  true,
	})
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()

	var exists bool

	err = tx.QueryRowContext(ctx, `
		SELECT EXISTS (
			SELECT 1
			FROM current_event_workers
			WHERE id = $1
		)
	`, assignmentID).Scan(&exists)

	if err != nil {
		return nil, err
	}

	if !exists {
		return nil, ErrAssignmentNotFound
	}

	rows, err := tx.QueryContext(
		ctx,
		`SELECT `+paymentColumns+`
		 FROM worker_payments
		 WHERE event_worker_id = $1
		 ORDER BY payment_date DESC, id DESC`,
		assignmentID,
	)

	if err != nil {
		return nil, err
	}
	defer rows.Close()

	payments := make([]WorkerPayment, 0)

	for rows.Next() {
		payment, err := scanWorkerPayment(rows)
		if err != nil {
			return nil, err
		}

		payments = append(payments, payment)
	}

	if err := rows.Err(); err != nil {
		return nil, err
	}

	if err := rows.Close(); err != nil {
		return nil, err
	}

	if err := tx.Commit(); err != nil {
		return nil, err
	}

	return payments, nil
}
