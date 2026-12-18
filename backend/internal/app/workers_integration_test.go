package app

import (
	"bytes"
	"context"
	"database/sql"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/auth"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/dashboard"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/events"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/finance"
	financeReport "github.com/vamshi1188/Sadgurucatering_os/backend/internal/finance/report"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/logger"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/migrations"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/workers"

	_ "github.com/lib/pq"
	"golang.org/x/crypto/bcrypt"
)

// openWorkersAPITestDB prepares an isolated database
// for authenticated worker API integration tests.
func openWorkersAPITestDB(t *testing.T) *sql.DB {
	t.Helper()

	databaseURL := os.Getenv("WORKERS_API_TEST_DATABASE_URL")

	if databaseURL == "" {
		t.Skip("WORKERS_API_TEST_DATABASE_URL is not configured")
	}

	parsed, err := url.Parse(databaseURL)

	if err != nil ||
		parsed.Path != "/sadguru_workers_api_test" ||
		parsed.Hostname() != "127.0.0.1" {
		t.Fatal("a dedicated local API test database is required")
	}

	db, err := sql.Open("postgres", databaseURL)
	if err != nil {
		t.Fatal(err)
	}

	t.Cleanup(func() {
		_ = db.Close()
	})

	ctx, cancel := context.WithTimeout(
		context.Background(),
		15*time.Second,
	)
	defer cancel()

	if err := db.PingContext(ctx); err != nil {
		t.Fatal(err)
	}

	var databaseName string
	var tableCount int

	err = db.QueryRowContext(ctx, `
		SELECT current_database()
	`).Scan(&databaseName)

	if err != nil {
		t.Fatal(err)
	}

	if databaseName != "sadguru_workers_api_test" {
		t.Fatal("unexpected test database")
	}

	err = db.QueryRowContext(ctx, `
		SELECT COUNT(*)
		FROM information_schema.tables
		WHERE table_schema = 'public'
	`).Scan(&tableCount)

	if err != nil {
		t.Fatal(err)
	}

	if tableCount != 0 {
		t.Fatal("API test database must be empty")
	}

	migrationPath, err := filepath.Abs(
		"../../migrations",
	)
	if err != nil {
		t.Fatal(err)
	}

	if err := migrations.Up(
		databaseURL,
		migrationPath,
	); err != nil {
		t.Fatal(err)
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

	if version != 8 || dirty {
		t.Fatalf(
			"expected clean migration 8, got %d dirty=%v",
			version,
			dirty,
		)
	}

	return db
}

// workersAPIClient sends real HTTP requests to a
// temporary application HTTP server.
type workersAPIClient struct {
	t       *testing.T
	client  *http.Client
	baseURL string
}

func (c *workersAPIClient) request(
	method string,
	path string,
	token string,
	input any,
	expectedStatus int,
	output any,
) {
	c.t.Helper()

	var body []byte

	if input != nil {
		var err error

		body, err = json.Marshal(input)
		if err != nil {
			c.t.Fatal(err)
		}
	}

	request, err := http.NewRequest(
		method,
		c.baseURL+path,
		bytes.NewReader(body),
	)

	if err != nil {
		c.t.Fatal(err)
	}

	request.Header.Set(
		"Content-Type",
		"application/json",
	)

	if token != "" {
		request.Header.Set(
			"Authorization",
			"Bearer "+token,
		)
	}

	resp, err := c.client.Do(request)
	if err != nil {
		c.t.Fatal(err)
	}
	defer resp.Body.Close()

	if resp.StatusCode != expectedStatus {
		c.t.Fatalf(
			"%s %s: expected status %d, got %d",
			method,
			path,
			expectedStatus,
			resp.StatusCode,
		)
	}

	if output != nil {
		envelope := struct {
			Data json.RawMessage `json:"data"`
		}{}

		if err := json.NewDecoder(
			resp.Body,
		).Decode(&envelope); err != nil {
			c.t.Fatal(err)
		}

		if err := json.Unmarshal(
			envelope.Data,
			output,
		); err != nil {
			c.t.Fatal(err)
		}
	}
}

// login authenticates through the application's
// existing login endpoint.
func (c *workersAPIClient) login(
	username string,
	password string,
) (string, int64) {
	c.t.Helper()

	var result struct {
		Token string `json:"token"`
		User  struct {
			ID   int64  `json:"id"`
			Role string `json:"role"`
		} `json:"user"`
	}

	c.request(
		http.MethodPost,
		"/api/v1/auth/login",
		"",
		map[string]string{
			"username": username,
			"password": password,
		},
		http.StatusOK,
		&result,
	)

	if result.Token == "" || result.User.ID <= 0 {
		c.t.Fatal("login returned an invalid identity")
	}

	return result.Token, result.User.ID
}

// TestWorkersAPIEndToEnd verifies real HTTP requests,
// bearer authentication, permissions and database writes.
func TestWorkersAPIEndToEnd(t *testing.T) {
	db := openWorkersAPITestDB(t)

	ctx, cancel := context.WithTimeout(
		context.Background(),
		60*time.Second,
	)
	defer cancel()

	const ownerPassword = "LocalTestOwner123!"
	const supervisorPassword = "LocalTestSupervisor123!"

	authHandler := auth.New(
		auth.NewRepository(db),
	)

	if err := authHandler.Bootstrap(
		ctx,
		"integration_owner",
		ownerPassword,
	); err != nil {
		t.Fatal(err)
	}

	// Create an active supervisor fixture.
	supervisorHash, err := bcrypt.GenerateFromPassword(
		[]byte(supervisorPassword),
		bcrypt.MinCost,
	)
	if err != nil {
		t.Fatal(err)
	}

	_, err = db.ExecContext(ctx, `
		INSERT INTO users (
			username,
			password_hash,
			role,
			active,
			must_change_password
		)
		VALUES ($1, $2, 'supervisor', TRUE, FALSE)
	`,
		"integration_supervisor",
		string(supervisorHash),
	)

	if err != nil {
		t.Fatal(err)
	}

	eventHandler := events.NewHandler(
		events.NewService(
			events.NewRepository(db),
		),
	)

	financeHandler := finance.NewHandler(
		finance.NewService(
			finance.NewRepository(db),
		),
	)

	dashboardHandler := dashboard.NewHandler(
		dashboard.NewService(
			dashboard.NewRepository(db),
		),
	)

	financeReportHandler := financeReport.NewHandler(
		financeReport.NewService(
			financeReport.NewRepository(db),
		),
	)

	workerHandler := workers.NewHandler(
		workers.NewService(
			workers.NewRepository(db),
		),
		auth.CurrentUserIdentity,
	)

	handler := buildHTTPHandler(
		authHandler,
		eventHandler,
		financeHandler,
		dashboardHandler,
		financeReportHandler,
		workerHandler,
		logger.New(io.Discard, "info"),
		"http://localhost:3000",
	)

	server := httptest.NewServer(handler)
	defer server.Close()

	client := &workersAPIClient{
		t:       t,
		client:  server.Client(),
		baseURL: server.URL,
	}

	client.client.Timeout = 10 * time.Second

	// 1. Verify authentication is mandatory.
	client.request(
		http.MethodGet,
		"/api/v1/workers",
		"",
		nil,
		http.StatusUnauthorized,
		nil,
	)

	t.Log("Unauthenticated request rejected")

	// 2. Authenticate owner and supervisor.
	ownerToken, ownerID := client.login(
		"integration_owner",
		ownerPassword,
	)

	supervisorToken, _ := client.login(
		"integration_supervisor",
		supervisorPassword,
	)

	t.Log("Owner and supervisor authentication passed")

	// 3. Verify the supervisor cannot create workers.
	client.request(
		http.MethodPost,
		"/api/v1/workers",
		supervisorToken,
		map[string]string{
			"name": "Unauthorized worker",
		},
		http.StatusForbidden,
		nil,
	)

	t.Log("Supervisor write restriction passed")

	// 4. Create an event through the existing API.
	eventDate := time.Now().In(
		time.FixedZone("IST", 19800),
	).Format("2006-01-02")

	var event events.Event

	client.request(
		http.MethodPost,
		"/api/v1/events",
		ownerToken,
		map[string]any{
			"title":       "Worker API Test Event",
			"event_date":  eventDate,
			"venue":       "Test Venue",
			"guest_count": 500,
			"status":      "upcoming",
		},
		http.StatusCreated,
		&event,
	)

	if event.ID <= 0 {
		t.Fatal("event creation failed")
	}

	t.Log("Existing event API passed")

	// 5. Register a worker.
	var worker workers.Worker

	client.request(
		http.MethodPost,
		"/api/v1/workers",
		ownerToken,
		map[string]string{
			"name":         "Ramesh",
			"phone":        "9876543210",
			"default_role": "Cook",
		},
		http.StatusCreated,
		&worker,
	)

	if worker.ID <= 0 || !worker.Active {
		t.Fatal("worker creation failed")
	}

	t.Log("Worker registration API passed")

	// 6. Verify supervisor read access.
	var workerList []workers.Worker

	client.request(
		http.MethodGet,
		"/api/v1/workers?search=Ramesh&active_only=true",
		supervisorToken,
		nil,
		http.StatusOK,
		&workerList,
	)

	if len(workerList) != 1 ||
		workerList[0].ID != worker.ID {
		t.Fatal("worker list returned incorrect results")
	}

	t.Log("Supervisor read access passed")

	// 7. Assign the worker to the event.
	eventWorkersPath := fmt.Sprintf(
		"/api/v1/events/%d/workers",
		event.ID,
	)

	assignInput := map[string]any{
		"worker_id":   worker.ID,
		"work_role":   "Cook",
		"agreed_wage": "1500.00",
	}

	var assignment workers.EventWorker

	client.request(
		http.MethodPost,
		eventWorkersPath,
		ownerToken,
		assignInput,
		http.StatusCreated,
		&assignment,
	)

	if assignment.ID <= 0 ||
		assignment.PaymentStatus != workers.StatusNotConfirmed {
		t.Fatal("worker assignment failed")
	}

	t.Log("Event worker assignment API passed")

	// 8. Reject duplicate assignments.
	client.request(
		http.MethodPost,
		eventWorkersPath,
		ownerToken,
		assignInput,
		http.StatusConflict,
		nil,
	)

	t.Log("Duplicate assignment protection passed")

	assignmentPath := fmt.Sprintf(
		"/api/v1/event-workers/%d",
		assignment.ID,
	)

	paymentPath := assignmentPath + "/payments"

	paymentInput := map[string]string{
		"amount":         "500.00",
		"payment_date":   eventDate,
		"payment_method": "cash",
		"request_id":     "20000000-0000-4000-8000-000000000001",
	}

	// 9. Reject payment before wage confirmation.
	client.request(
		http.MethodPost,
		paymentPath,
		ownerToken,
		paymentInput,
		http.StatusConflict,
		nil,
	)

	t.Log("Unconfirmed wage protection passed")

	// 10. Confirm earned wages.
	client.request(
		http.MethodPut,
		assignmentPath,
		ownerToken,
		map[string]any{
			"work_role":   "Cook",
			"agreed_wage": "1500.00",
			"earned_wage": "1500.00",
			"notes":       "Test completed work",
		},
		http.StatusOK,
		&assignment,
	)

	if assignment.PaymentStatus != workers.StatusUnpaid {
		t.Fatal("wage confirmation failed")
	}

	t.Log("Wage confirmation API passed")

	// 11. Verify supervisor cannot record payments.
	client.request(
		http.MethodPost,
		paymentPath,
		supervisorToken,
		paymentInput,
		http.StatusForbidden,
		nil,
	)

	t.Log("Payment permission protection passed")

	// 12. Record a partial payment.
	var payment workers.WorkerPayment

	client.request(
		http.MethodPost,
		paymentPath,
		ownerToken,
		paymentInput,
		http.StatusCreated,
		&payment,
	)

	if payment.Amount != "500.00" ||
		payment.RecordedBy == nil ||
		*payment.RecordedBy != ownerID {
		t.Fatal("payment recording failed")
	}

	t.Log("Payment API and authenticated recorder passed")

	// 13. Retry the identical payment request.
	var retry workers.WorkerPayment

	client.request(
		http.MethodPost,
		paymentPath,
		ownerToken,
		paymentInput,
		http.StatusCreated,
		&retry,
	)

	if retry.ID != payment.ID {
		t.Fatal("duplicate payment created")
	}

	t.Log("Payment retry protection passed")

	// 14. Reject overpayment.
	client.request(
		http.MethodPost,
		paymentPath,
		ownerToken,
		map[string]string{
			"amount":         "1001.00",
			"payment_date":   eventDate,
			"payment_method": "cash",
			"request_id":     "20000000-0000-4000-8000-000000000002",
		},
		http.StatusConflict,
		nil,
	)

	t.Log("Overpayment protection passed")

	// 15. Verify consolidated event wages.
	var summary workers.EventWorkerSummary

	client.request(
		http.MethodGet,
		eventWorkersPath,
		supervisorToken,
		nil,
		http.StatusOK,
		&summary,
	)

	if summary.TotalWorkers != 1 ||
		summary.TotalEarnedWages != "1500.00" ||
		summary.TotalPaid != "500.00" ||
		summary.TotalPending != "1000.00" ||
		summary.PartiallyPaidWorkers != 1 {
		t.Fatalf("incorrect wage summary: %+v", summary)
	}

	t.Log("Event wage summary API passed")

	// 16. Settle the remaining wages.
	client.request(
		http.MethodPost,
		paymentPath,
		ownerToken,
		map[string]string{
			"amount":         "1000.00",
			"payment_date":   eventDate,
			"payment_method": "upi",
			"request_id":     "20000000-0000-4000-8000-000000000003",
		},
		http.StatusCreated,
		nil,
	)

	client.request(
		http.MethodGet,
		eventWorkersPath,
		ownerToken,
		nil,
		http.StatusOK,
		&summary,
	)

	if summary.TotalPaid != "1500.00" ||
		summary.TotalPending != "0.00" ||
		summary.FullyPaidWorkers != 1 {
		t.Fatal("full settlement failed")
	}

	t.Log("Full settlement API passed")

	// 17. Retrieve payment history.
	var payments []workers.WorkerPayment

	client.request(
		http.MethodGet,
		paymentPath,
		supervisorToken,
		nil,
		http.StatusOK,
		&payments,
	)

	if len(payments) != 2 {
		t.Fatalf("expected 2 payments, got %d", len(payments))
	}

	t.Log("Payment history API passed")

	// 18. Verify existing financial route remains available.
	client.request(
		http.MethodGet,
		fmt.Sprintf(
			"/api/v1/events/%d/financials",
			event.ID,
		),
		ownerToken,
		nil,
		http.StatusOK,
		nil,
	)

	t.Log("Existing financial route passed")

	// 19. Revoke the supervisor session.
	client.request(
		http.MethodPost,
		"/api/v1/auth/logout",
		supervisorToken,
		nil,
		http.StatusOK,
		nil,
	)

	client.request(
		http.MethodGet,
		"/api/v1/workers",
		supervisorToken,
		nil,
		http.StatusUnauthorized,
		nil,
	)

	t.Log("Session revocation passed")

	t.Log("All worker end-to-end API checks passed")
}
