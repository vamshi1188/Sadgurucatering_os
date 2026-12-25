package workers

import (
	"context"
	"errors"
	"testing"
	"time"

	"github.com/DATA-DOG/go-sqlmock"
)

const testRequestID = "550e8400-e29b-41d4-a716-446655440000"

func newWorkerTestRepository(
	t *testing.T,
) (*Repository, sqlmock.Sqlmock) {
	t.Helper()

	db, mock, err := sqlmock.New()
	if err != nil {
		t.Fatal(err)
	}

	t.Cleanup(func() {
		if err := mock.ExpectationsWereMet(); err != nil {
			t.Errorf("unmet SQL expectations: %v", err)
		}

		_ = db.Close()
	})

	return NewRepository(db), mock
}

func TestCreateWorker(t *testing.T) {
	repo, mock := newWorkerTestRepository(t)

	now := time.Now().UTC()
	phone := "9876543210"
	role := "Cook"

	mock.ExpectQuery(`INSERT INTO workers`).
		WithArgs("Ramesh", phone, role, nil).
		WillReturnRows(sqlmock.NewRows([]string{
			"id",
			"name",
			"phone",
			"default_role", "address",
			"active",
			"created_at",
			"updated_at",
		}).AddRow(
			int64(1),
			"Ramesh",
			phone,
			role, nil,
			true,
			now,
			now,
		))

	worker, err := repo.CreateWorker(
		context.Background(),
		"Ramesh",
		&phone,
		&role, nil,
	)

	if err != nil {
		t.Fatalf("CreateWorker failed: %v", err)
	}

	if worker.ID != 1 {
		t.Errorf("unexpected worker ID: %d", worker.ID)
	}

	if worker.Name != "Ramesh" {
		t.Errorf("unexpected worker name: %s", worker.Name)
	}

	if !worker.Active {
		t.Error("new worker should be active")
	}

	if worker.Phone == nil || *worker.Phone != phone {
		t.Error("incorrect worker phone")
	}
}

func TestGetWorkerNotFound(t *testing.T) {
	repo, mock := newWorkerTestRepository(t)

	mock.ExpectQuery(`FROM workers WHERE id = \$1`).
		WithArgs(int64(999)).
		WillReturnRows(sqlmock.NewRows([]string{
			"id",
			"name",
			"phone",
			"default_role", "address",
			"active",
			"created_at",
			"updated_at",
		}))

	_, err := repo.GetWorkerByID(
		context.Background(),
		999,
	)

	if !errors.Is(err, ErrWorkerNotFound) {
		t.Fatalf("expected ErrWorkerNotFound, got %v", err)
	}
}

func TestAssignInactiveWorker(t *testing.T) {
	repo, mock := newWorkerTestRepository(t)

	mock.ExpectBegin()

	mock.ExpectQuery(`SELECT id FROM events`).
		WithArgs(int64(1)).
		WillReturnRows(
			sqlmock.NewRows([]string{"id"}).
				AddRow(int64(1)),
		)

	mock.ExpectQuery(`SELECT active FROM workers`).
		WithArgs(int64(5)).
		WillReturnRows(
			sqlmock.NewRows([]string{"active"}).
				AddRow(false),
		)

	mock.ExpectRollback()

	_, err := repo.AssignWorker(
		context.Background(),
		1,
		5,
		"Cook",
		"1500.00",
		nil,
	)

	if !errors.Is(err, ErrInactiveWorker) {
		t.Fatalf("expected ErrInactiveWorker, got %v", err)
	}
}

func TestDuplicateWorkerAssignment(t *testing.T) {
	repo, mock := newWorkerTestRepository(t)

	mock.ExpectBegin()

	mock.ExpectQuery(`SELECT id FROM events`).
		WithArgs(int64(1)).
		WillReturnRows(
			sqlmock.NewRows([]string{"id"}).
				AddRow(int64(1)),
		)

	mock.ExpectQuery(`SELECT active FROM workers`).
		WithArgs(int64(5)).
		WillReturnRows(
			sqlmock.NewRows([]string{"active"}).
				AddRow(true),
		)

	mock.ExpectQuery(`INSERT INTO event_workers`).
		WithArgs(
			int64(1),
			int64(5),
			"Cook",
			"1500.00",
			nil,
		).
		WillReturnRows(
			sqlmock.NewRows([]string{"id"}),
		)

	mock.ExpectRollback()

	_, err := repo.AssignWorker(
		context.Background(),
		1,
		5,
		"Cook",
		"1500.00",
		nil,
	)

	if !errors.Is(err, ErrDuplicateAssignment) {
		t.Fatalf(
			"expected ErrDuplicateAssignment, got %v",
			err,
		)
	}
}

func expectAssignmentLock(mock sqlmock.Sqlmock) {
	mock.ExpectQuery(
		`SELECT id FROM current_event_workers WHERE id = \$1 FOR UPDATE`,
	).
		WithArgs(int64(10)).
		WillReturnRows(
			sqlmock.NewRows([]string{"id"}).
				AddRow(int64(10)),
		)
}

func expectPaymentRequestNotFound(
	mock sqlmock.Sqlmock,
	amount string,
) {
	mock.ExpectQuery(`FROM worker_payments WHERE request_id`).
		WithArgs(
			testRequestID,
			int64(10),
			amount,
			"2026-12-18",
			"cash",
			nil, nil, int64(1),
		).
		WillReturnRows(
			sqlmock.NewRows([]string{"id", "matches"}),
		)
}

func paymentTestRows() *sqlmock.Rows {
	return sqlmock.NewRows([]string{
		"id",
		"event_worker_id",
		"amount",
		"payment_date",
		"payment_method",
		"payment_reference",
		"request_id",
		"recorded_by",
		"created_at", "payer",
	}).AddRow(
		int64(1),
		int64(10),
		"500.00",
		"2026-12-18",
		"cash",
		nil,
		testRequestID,
		int64(1),
		time.Now().UTC(), nil,
	)
}

func TestRecordPartialPayment(t *testing.T) {
	repo, mock := newWorkerTestRepository(t)

	mock.ExpectBegin()

	expectAssignmentLock(mock)

	expectPaymentRequestNotFound(mock, "500.00")

	mock.ExpectQuery(`TRUNC`).
		WithArgs(int64(10), "500.00").
		WillReturnRows(sqlmock.NewRows([]string{
			"valid_amount",
			"wage_confirmed",
			"within_balance",
		}).AddRow(true, true, true))

	mock.ExpectQuery(`INSERT INTO worker_payments`).
		WithArgs(
			int64(10),
			"500.00",
			"2026-12-18",
			"cash",
			nil,
			testRequestID,
			int64(1), nil,
		).
		WillReturnRows(paymentTestRows())

	mock.ExpectCommit()

	payment, err := repo.RecordPayment(
		context.Background(),
		10,
		"500.00",
		"2026-12-18",
		MethodCash,
		nil,
		testRequestID,
		1, nil,
	)

	if err != nil {
		t.Fatalf("RecordPayment failed: %v", err)
	}

	if payment.Amount != "500.00" {
		t.Errorf("incorrect payment amount: %s", payment.Amount)
	}

	if payment.EventWorkerID != 10 {
		t.Error("incorrect worker assignment")
	}

	if payment.RequestID != testRequestID {
		t.Error("incorrect payment request ID")
	}
}

func TestRejectInvalidPayments(t *testing.T) {
	tests := []struct {
		name          string
		amount        string
		validAmount   bool
		wageConfirmed bool
		withinBalance bool
		expectedError error
	}{
		{
			name:          "zero payment",
			amount:        "0.00",
			validAmount:   false,
			wageConfirmed: true,
			withinBalance: true,
			expectedError: ErrInvalidAmount,
		},
		{
			name:          "negative payment",
			amount:        "-500.00",
			validAmount:   false,
			wageConfirmed: true,
			withinBalance: true,
			expectedError: ErrInvalidAmount,
		},
		{
			name:          "excess decimal places",
			amount:        "500.123",
			validAmount:   false,
			wageConfirmed: true,
			withinBalance: true,
			expectedError: ErrInvalidAmount,
		},
		{
			name:          "unconfirmed wage",
			amount:        "500.00",
			validAmount:   true,
			wageConfirmed: false,
			withinBalance: false,
			expectedError: ErrWageNotConfirmed,
		},
		{
			name:          "overpayment",
			amount:        "5000.00",
			validAmount:   true,
			wageConfirmed: true,
			withinBalance: false,
			expectedError: ErrOverpayment,
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			repo, mock := newWorkerTestRepository(t)

			mock.ExpectBegin()

			expectAssignmentLock(mock)

			expectPaymentRequestNotFound(mock, tt.amount)

			mock.ExpectQuery(`TRUNC`).
				WithArgs(int64(10), tt.amount).
				WillReturnRows(sqlmock.NewRows([]string{
					"valid_amount",
					"wage_confirmed",
					"within_balance",
				}).AddRow(
					tt.validAmount,
					tt.wageConfirmed,
					tt.withinBalance,
				))

			mock.ExpectRollback()

			_, err := repo.RecordPayment(
				context.Background(),
				10,
				tt.amount,
				"2026-12-18",
				MethodCash,
				nil,
				testRequestID,
				1, nil,
			)

			if !errors.Is(err, tt.expectedError) {
				t.Fatalf(
					"expected %v, got %v",
					tt.expectedError,
					err,
				)
			}
		})
	}
}

func TestDuplicatePaymentReturnsOriginal(t *testing.T) {
	repo, mock := newWorkerTestRepository(t)

	mock.ExpectBegin()

	expectAssignmentLock(mock)

	mock.ExpectQuery(`FROM worker_payments WHERE request_id`).
		WithArgs(
			testRequestID,
			int64(10),
			"500.00",
			"2026-12-18",
			"cash",
			nil, nil, int64(1),
		).
		WillReturnRows(
			sqlmock.NewRows([]string{"id", "matches"}).
				AddRow(int64(1), true),
		)

	mock.ExpectQuery(`FROM worker_payments WHERE id`).
		WithArgs(int64(1)).
		WillReturnRows(paymentTestRows())

	mock.ExpectCommit()

	payment, err := repo.RecordPayment(
		context.Background(),
		10,
		"500.00",
		"2026-12-18",
		MethodCash,
		nil,
		testRequestID,
		1, nil,
	)

	if err != nil {
		t.Fatal(err)
	}

	if payment.ID != 1 {
		t.Error("expected original payment to be returned")
	}
}

func TestPaymentRequestConflict(t *testing.T) {
	repo, mock := newWorkerTestRepository(t)

	mock.ExpectBegin()

	expectAssignmentLock(mock)

	mock.ExpectQuery(`FROM worker_payments WHERE request_id`).
		WithArgs(
			testRequestID,
			int64(10),
			"700.00",
			"2026-12-18",
			"cash",
			nil, nil, int64(1),
		).
		WillReturnRows(
			sqlmock.NewRows([]string{"id", "matches"}).
				AddRow(int64(1), false),
		)

	mock.ExpectRollback()

	_, err := repo.RecordPayment(
		context.Background(),
		10,
		"700.00",
		"2026-12-18",
		MethodCash,
		nil,
		testRequestID,
		1, nil,
	)

	if !errors.Is(err, ErrPaymentConflict) {
		t.Fatalf("expected ErrPaymentConflict, got %v", err)
	}
}

func TestCannotReduceWagesBelowPaidAmount(t *testing.T) {
	repo, mock := newWorkerTestRepository(t)

	earnedWage := "400.00"

	mock.ExpectBegin()

	expectAssignmentLock(mock)

	mock.ExpectQuery(`UPDATE event_workers`).
		WithArgs(
			int64(10),
			"Cook",
			"1500.00",
			earnedWage,
			nil,
		).
		WillReturnRows(
			sqlmock.NewRows([]string{"id"}),
		)

	mock.ExpectRollback()

	_, err := repo.UpdateEventWorker(
		context.Background(),
		10,
		"Cook",
		"1500.00",
		&earnedWage,
		nil,
	)

	if !errors.Is(err, ErrWageBelowPaid) {
		t.Fatalf("expected ErrWageBelowPaid, got %v", err)
	}
}
