package workers

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"net/url"
	"os"
	"path/filepath"
	"testing"
	"time"

	_ "github.com/lib/pq"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/migrations"
)

// openWorkerIntegrationDB connects only to an explicitly
// configured, empty worker integration test database.
func openWorkerIntegrationDB(t *testing.T) *sql.DB {
	t.Helper()

	databaseURL := os.Getenv("WORKERS_TEST_DATABASE_URL")

	if databaseURL == "" {
		t.Skip("WORKERS_TEST_DATABASE_URL is not configured")
	}

	parsed, err := url.Parse(databaseURL)
	if err != nil {
		t.Fatal("invalid integration database URL")
	}

	// Prevent accidental use of the application database.
	if parsed.Path != "/sadguru_workers_test" {
		t.Fatal("integration tests require sadguru_workers_test")
	}

	db, err := sql.Open("postgres", databaseURL)
	if err != nil {
		t.Fatal(err)
	}

	original := db
	t.Cleanup(func() { _ = original.Close() })

	ctx, cancel := context.WithTimeout(
		context.Background(),
		10*time.Second,
	)
	defer cancel()

	if err := db.PingContext(ctx); err != nil {
		t.Fatalf("database connection failed: %v", err)
	}

	var databaseName string

	err = db.QueryRowContext(
		ctx,
		`SELECT current_database()`,
	).Scan(&databaseName)

	if err != nil {
		t.Fatal(err)
	}

	if databaseName != "sadguru_workers_test" {
		t.Fatal("unexpected database name")
	}

	// The test database must be empty.
	var tableCount int

	err = db.QueryRowContext(ctx, `
		SELECT COUNT(*)
		FROM information_schema.tables
		WHERE table_schema = 'public'
	`).Scan(&tableCount)

	if err != nil {
		t.Fatal(err)
	}

	if tableCount != 0 {
		t.Fatal("integration database must be empty")
	}

	// Isolate each suite while retaining the empty-public-schema guard.
	schema := fmt.Sprintf("worker_test_%d", time.Now().UnixNano())
	if _, err := db.ExecContext(ctx, "CREATE SCHEMA "+schema); err != nil {
		t.Fatal(err)
	}
	query := parsed.Query()
	query.Set("search_path", schema)
	parsed.RawQuery = query.Encode()
	databaseURL = parsed.String()
	scoped, err := sql.Open("postgres", databaseURL)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = scoped.Close() })
	db = scoped

	migrationsPath, err := filepath.Abs(
		"../../migrations",
	)
	if err != nil {
		t.Fatal(err)
	}

	if err := migrations.Up(
		databaseURL,
		migrationsPath,
	); err != nil {
		t.Fatalf("database migration failed: %v", err)
	}

	var version int
	var dirty bool

	err = db.QueryRowContext(ctx, `
		SELECT version, dirty
		FROM schema_migrations
	`).Scan(&version, &dirty)

	if err != nil {
		t.Fatal(err)
	}

	latest, err := migrations.Latest(migrationsPath)
	if err != nil {
		t.Fatal(err)
	}
	if version != latest || dirty {
		t.Fatalf(
			"expected clean migration version %d, got version=%d dirty=%v", latest,
			version,
			dirty,
		)
	}

	return db
}

// createIntegrationFixtures creates a test event and user.
func createIntegrationFixtures(
	t *testing.T,
	ctx context.Context,
	db *sql.DB,
) (int64, int64) {
	t.Helper()

	var eventID int64
	var userID int64

	err := db.QueryRowContext(ctx, `
		INSERT INTO events (
			title,
			event_date,
			venue,
			guest_count,
			status
		)
		VALUES (
			'Worker Integration Test',
			'2026-12-18',
			'Test Venue',
			500,
			'completed'
		)
		RETURNING id
	`).Scan(&eventID)

	if err != nil {
		t.Fatal(err)
	}

	err = db.QueryRowContext(ctx, `
		INSERT INTO users (
			username,
			password_hash,
			role
		)
		VALUES (
			'integration_owner',
			'not-a-real-password-hash',
			'owner'
		)
		RETURNING id
	`).Scan(&userID)

	if err != nil {
		t.Fatal(err)
	}

	return eventID, userID
}

// TestWorkersPostgresIntegration verifies the complete
// worker lifecycle against a real PostgreSQL database.
func TestWorkersPostgresIntegration(t *testing.T) {
	db := openWorkerIntegrationDB(t)

	ctx, cancel := context.WithTimeout(
		context.Background(),
		60*time.Second,
	)
	defer cancel()

	repo := NewRepository(db)
	service := NewService(repo)

	service.now = func() time.Time {
		return time.Date(
			2026, 12, 18,
			12, 0, 0, 0,
			time.UTC,
		)
	}

	eventID, userID := createIntegrationFixtures(
		t,
		ctx,
		db,
	)

	// 1. Register a worker.
	phone := "9876543210"
	role := "Cook"

	worker, err := service.CreateWorker(
		ctx,
		CreateWorkerInput{
			Name:        "Ramesh",
			Phone:       &phone,
			DefaultRole: &role,
		},
	)
	if err != nil {
		t.Fatal(err)
	}

	if worker.ID <= 0 || !worker.Active {
		t.Fatal("worker registration failed")
	}

	t.Log("Worker registration passed")

	// 2. Search for the worker.
	results, err := service.ListWorkers(
		ctx,
		"ramesh",
		true,
	)
	if err != nil {
		t.Fatal(err)
	}

	if len(results) != 1 ||
		results[0].ID != worker.ID {
		t.Fatal("worker search failed")
	}

	t.Log("Worker search passed")

	// 3. Assign the worker to the event.
	assignment, err := service.AssignWorker(
		ctx,
		eventID,
		AssignWorkerInput{
			WorkerID:   worker.ID,
			WorkRole:   "Cook",
			AgreedWage: "1500.00",
		},
	)
	if err != nil {
		t.Fatal(err)
	}

	if assignment.PaymentStatus != StatusNotConfirmed {
		t.Fatal("new wages should be unconfirmed")
	}

	if assignment.PendingAmount != nil {
		t.Fatal("unconfirmed wages must have no pending amount")
	}

	t.Log("Worker assignment passed")

	// 4. Reject duplicate assignments.
	_, err = service.AssignWorker(
		ctx,
		eventID,
		AssignWorkerInput{
			WorkerID:   worker.ID,
			WorkRole:   "Cook",
			AgreedWage: "1500.00",
		},
	)

	if !errors.Is(err, ErrDuplicateAssignment) {
		t.Fatalf("expected duplicate assignment error, got %v", err)
	}

	t.Log("Duplicate assignment protection passed")

	// Prepare a payment request.
	paymentInput := RecordPaymentInput{
		Amount:        "500.00",
		PaymentDate:   "2026-12-18",
		PaymentMethod: MethodCash,
		RequestID:     "10000000-0000-4000-8000-000000000001",
	}

	// 5. Reject payment before wage confirmation.
	_, err = service.RecordPayment(
		ctx,
		assignment.ID,
		paymentInput,
		userID,
	)

	if !errors.Is(err, ErrWageNotConfirmed) {
		t.Fatalf("expected unconfirmed wage error, got %v", err)
	}

	t.Log("Unconfirmed wage protection passed")

	// 6. Confirm earned wages.
	earnedWage := "1500.00"

	assignment, err = service.UpdateEventWorker(
		ctx,
		assignment.ID,
		UpdateEventWorkerInput{
			WorkRole:   "Cook",
			AgreedWage: "1500.00",
			EarnedWage: &earnedWage,
		},
	)
	if err != nil {
		t.Fatal(err)
	}

	if assignment.PaymentStatus != StatusUnpaid ||
		assignment.PendingAmount == nil ||
		*assignment.PendingAmount != "1500.00" {
		t.Fatal("wage confirmation failed")
	}

	t.Log("Wage confirmation passed")

	// 7. Record a partial payment.
	payment, err := service.RecordPayment(
		ctx,
		assignment.ID,
		paymentInput,
		userID,
	)
	if err != nil {
		t.Fatal(err)
	}

	if payment.Amount != "500.00" {
		t.Fatal("incorrect payment amount")
	}

	if payment.RecordedBy == nil ||
		*payment.RecordedBy != userID {
		t.Fatal("incorrect payment recorder")
	}

	t.Log("Partial payment passed")

	// 8. Retry the identical payment.
	retry, err := service.RecordPayment(
		ctx,
		assignment.ID,
		paymentInput,
		userID,
	)
	if err != nil {
		t.Fatal(err)
	}

	if retry.ID != payment.ID {
		t.Fatal("duplicate payment was created")
	}

	t.Log("Payment idempotency passed")

	// 9. Reject a conflicting request ID.
	conflictingPayment := paymentInput
	conflictingPayment.Amount = "600.00"

	_, err = service.RecordPayment(
		ctx,
		assignment.ID,
		conflictingPayment,
		userID,
	)

	if !errors.Is(err, ErrPaymentConflict) {
		t.Fatalf("expected payment conflict, got %v", err)
	}

	t.Log("Payment conflict protection passed")

	// 10. Verify event wage summary.
	summary, err := service.GetEventWorkerSummary(
		ctx,
		eventID,
	)
	if err != nil {
		t.Fatal(err)
	}

	if summary.TotalWorkers != 1 ||
		summary.TotalEarnedWages != "1500.00" ||
		summary.TotalPaid != "500.00" ||
		summary.TotalPending != "1000.00" ||
		summary.PartiallyPaidWorkers != 1 {
		t.Fatalf("incorrect wage summary: %+v", summary)
	}

	t.Log("Event wage summary passed")

	// 11. Reject overpayment.
	overpayment := paymentInput
	overpayment.Amount = "1001.00"
	overpayment.RequestID =
		"10000000-0000-4000-8000-000000000002"

	_, err = service.RecordPayment(
		ctx,
		assignment.ID,
		overpayment,
		userID,
	)

	if !errors.Is(err, ErrOverpayment) {
		t.Fatalf("expected overpayment error, got %v", err)
	}

	t.Log("Overpayment protection passed")

	// 12. Reject earned wages below existing payments.
	reducedWage := "400.00"

	_, err = service.UpdateEventWorker(
		ctx,
		assignment.ID,
		UpdateEventWorkerInput{
			WorkRole:   "Cook",
			AgreedWage: "1500.00",
			EarnedWage: &reducedWage,
		},
	)

	if !errors.Is(err, ErrWageBelowPaid) {
		t.Fatalf("expected wage reduction error, got %v", err)
	}

	t.Log("Wage reduction protection passed")

	// 13. Submit two concurrent payments of 750.00.
	// Only one should succeed because the balance is 1000.00.
	start := make(chan struct{})
	paymentErrors := make(chan error, 2)

	requestIDs := []string{
		"10000000-0000-4000-8000-000000000003",
		"10000000-0000-4000-8000-000000000004",
	}

	for _, requestID := range requestIDs {
		go func(id string) {
			<-start

			_, err := service.RecordPayment(
				ctx,
				assignment.ID,
				RecordPaymentInput{
					Amount:        "750.00",
					PaymentDate:   "2026-12-18",
					PaymentMethod: MethodUPI,
					RequestID:     id,
				},
				userID,
			)

			paymentErrors <- err
		}(requestID)
	}

	close(start)

	successCount := 0
	overpaymentCount := 0

	for i := 0; i < 2; i++ {
		err := <-paymentErrors

		switch {
		case err == nil:
			successCount++

		case errors.Is(err, ErrOverpayment):
			overpaymentCount++

		default:
			t.Errorf("unexpected concurrent payment error: %v", err)
		}
	}

	if successCount != 1 || overpaymentCount != 1 {
		t.Fatalf(
			"expected one success and one rejection, got %d successes and %d rejections",
			successCount,
			overpaymentCount,
		)
	}

	assignment, err = service.GetEventWorkerByID(
		ctx,
		assignment.ID,
	)
	if err != nil {
		t.Fatal(err)
	}

	if assignment.PaidAmount != "1250.00" ||
		assignment.PendingAmount == nil ||
		*assignment.PendingAmount != "250.00" {
		t.Fatal("incorrect balance after concurrent payments")
	}

	t.Log("Concurrent payment protection passed")

	// 14. Settle the remaining balance.
	_, err = service.RecordPayment(
		ctx,
		assignment.ID,
		RecordPaymentInput{
			Amount:        "250.00",
			PaymentDate:   "2026-12-18",
			PaymentMethod: MethodCash,
			RequestID:     "10000000-0000-4000-8000-000000000005",
		},
		userID,
	)
	if err != nil {
		t.Fatal(err)
	}

	summary, err = service.GetEventWorkerSummary(
		ctx,
		eventID,
	)
	if err != nil {
		t.Fatal(err)
	}

	if summary.TotalPaid != "1500.00" ||
		summary.TotalPending != "0.00" ||
		summary.FullyPaidWorkers != 1 {
		t.Fatal("final wage settlement failed")
	}

	t.Log("Full wage settlement passed")

	// 15. Verify payment history.
	payments, err := service.ListWorkerPayments(
		ctx,
		assignment.ID,
	)
	if err != nil {
		t.Fatal(err)
	}

	if len(payments) != 3 {
		t.Fatalf(
			"expected 3 payments, got %d",
			len(payments),
		)
	}

	t.Log("Payment history passed")

	// 16. Deactivate the worker.
	worker, err = service.SetWorkerActive(
		ctx,
		worker.ID,
		false,
	)
	if err != nil {
		t.Fatal(err)
	}

	if worker.Active {
		t.Fatal("worker deactivation failed")
	}

	results, err = service.ListWorkers(
		ctx,
		"",
		true,
	)
	if err != nil {
		t.Fatal(err)
	}

	if len(results) != 0 {
		t.Fatal("inactive worker appeared in active list")
	}

	// Historical assignments must remain accessible.
	_, err = service.GetEventWorkerByID(
		ctx,
		assignment.ID,
	)
	if err != nil {
		t.Fatal(err)
	}

	t.Log("Worker deactivation and history preservation passed")

	// 17. Prevent accidental event deletion.
	_, err = db.ExecContext(
		ctx,
		`DELETE FROM events WHERE id = $1`,
		eventID,
	)

	if err == nil {
		t.Fatal("event with worker history must not be deleted")
	}

	t.Log("Event deletion protection passed")

	t.Log("All worker PostgreSQL integration checks passed")
}

func TestConfirmedAssignmentCannotDisappearPostgres(t *testing.T) {
	db := openWorkerIntegrationDB(t)
	ctx := context.Background()
	event, _ := createIntegrationFixtures(t, ctx, db)
	service := NewService(NewRepository(db))
	worker, err := service.CreateWorker(ctx, CreateWorkerInput{Name: "Cook"})
	if err != nil {
		t.Fatal(err)
	}
	assign := func() EventWorker {
		t.Helper()
		a, err := service.AssignWorker(ctx, event, AssignWorkerInput{WorkerID: worker.ID, WorkRole: "Cook", AgreedWage: "500"})
		if err != nil {
			t.Fatal(err)
		}
		return a
	}
	first := assign()
	if err := service.RemoveAssignment(ctx, first.ID); err != nil {
		t.Fatal(err)
	}
	second := assign()
	if first.ID == second.ID {
		t.Fatal("reused removed assignment")
	}
	for _, wage := range []string{"0.00", "500.00"} {
		update := UpdateEventWorkerInput{WorkRole: "Cook", AgreedWage: "500", EarnedWage: &wage}
		if _, err := service.UpdateEventWorker(ctx, second.ID, update); err != nil {
			t.Fatal(err)
		}
		if err := service.RemoveAssignment(ctx, second.ID); !errors.Is(err, ErrAssignmentLocked) {
			t.Fatal(err)
		}
		update.EarnedWage = nil
		if _, err := service.UpdateEventWorker(ctx, second.ID, update); !errors.Is(err, ErrAssignmentLocked) {
			t.Fatal(err)
		}
		summary, err := service.GetEventWorkerSummary(ctx, event)
		if err != nil || summary.TotalWorkers != 1 || summary.UnconfirmedWorkers != 0 || summary.TotalPending != wage {
			t.Fatal(summary, err)
		}
	}
}

func TestConcurrentConfirmationRemovalPostgres(t *testing.T) {
	db := openWorkerIntegrationDB(t)
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	event, _ := createIntegrationFixtures(t, ctx, db)
	service := NewService(NewRepository(db))
	worker, err := service.CreateWorker(ctx, CreateWorkerInput{Name: "Cook"})
	if err != nil {
		t.Fatal(err)
	}
	a, err := service.AssignWorker(ctx, event, AssignWorkerInput{WorkerID: worker.ID, WorkRole: "Cook", AgreedWage: "500"})
	if err != nil {
		t.Fatal(err)
	}
	confirms := make(chan error, 1)
	go func() {
		wage := "500"
		_, err := service.UpdateEventWorker(ctx, a.ID, UpdateEventWorkerInput{WorkRole: "Cook", AgreedWage: "500", EarnedWage: &wage})
		confirms <- err
	}()
	removal := service.RemoveAssignment(ctx, a.ID)
	confirm := <-confirms
	summary, err := service.GetEventWorkerSummary(ctx, event)
	if err != nil {
		t.Fatal(err)
	}
	if confirm == nil {
		if !errors.Is(removal, ErrAssignmentLocked) || summary.TotalPending != "500.00" {
			t.Fatal(removal, summary)
		}
	} else if !errors.Is(confirm, ErrAssignmentNotFound) || removal != nil || summary.TotalWorkers != 0 {
		t.Fatal(confirm, removal, summary)
	}
}
