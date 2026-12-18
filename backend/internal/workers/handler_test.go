package workers

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/response"
)

// newWorkerTestHandler creates a handler with a simulated
// authenticated user for isolated HTTP testing.
func newWorkerTestHandler(
	service *Service,
	userID int64,
	role string,
) *Handler {
	return NewHandler(
		service,
		func(_ *http.Request) (int64, string) {
			return userID, role
		},
	)
}

// executeWorkerRequest executes an HTTP request against
// the worker handler without starting an HTTP server.
func executeWorkerRequest(
	handler *Handler,
	method string,
	path string,
	body string,
) *httptest.ResponseRecorder {
	request := httptest.NewRequest(
		method,
		path,
		strings.NewReader(body),
	)

	request.Header.Set(
		"Content-Type",
		"application/json",
	)

	recorder := httptest.NewRecorder()

	handler.ServeHTTP(recorder, request)

	return recorder
}

// assertWorkerAPIError verifies the HTTP status and
// standard application error response.
func assertWorkerAPIError(
	t *testing.T,
	recorder *httptest.ResponseRecorder,
	expectedStatus int,
	expectedCode string,
) {
	t.Helper()

	if recorder.Code != expectedStatus {
		t.Fatalf(
			"expected status %d, got %d: %s",
			expectedStatus,
			recorder.Code,
			recorder.Body.String(),
		)
	}

	var result response.ErrorResponse

	if err := json.Unmarshal(
		recorder.Body.Bytes(),
		&result,
	); err != nil {
		t.Fatalf("invalid JSON response: %v", err)
	}

	if result.Error.Code != expectedCode {
		t.Errorf(
			"expected error code %q, got %q",
			expectedCode,
			result.Error.Code,
		)
	}

	if result.Error.Message == "" {
		t.Error("error message should not be empty")
	}
}

// Test worker route identification.
func TestIsWorkerPath(t *testing.T) {
	tests := []struct {
		path  string
		valid bool
	}{
		{"/api/v1/workers", true},
		{"/api/v1/workers/1", true},
		{"/api/v1/workers/1/active", true},
		{"/api/v1/events/1/workers", true},
		{"/api/v1/event-workers/1", true},
		{"/api/v1/event-workers/1/payments", true},
		{"/api/v1/events", false},
		{"/api/v1/events/1", false},
		{"/api/v1/events/1/financials", false},
		{"/api/v1/events/1/expenses", false},
		{"/api/v1/users", false},
		{"/api/v1/workers-other", false},
		{"/workers", false},
		{"/", false},
	}

	for _, tt := range tests {
		t.Run(tt.path, func(t *testing.T) {
			if IsWorkerPath(tt.path) != tt.valid {
				t.Errorf(
					"unexpected route match for %s",
					tt.path,
				)
			}
		})
	}
}

// Unauthenticated requests must never reach the service.
func TestWorkerHandlerRequiresAuthentication(t *testing.T) {
	handler := newWorkerTestHandler(
		NewService(nil),
		0,
		"",
	)

	recorder := executeWorkerRequest(
		handler,
		http.MethodGet,
		"/api/v1/workers",
		"",
	)

	assertWorkerAPIError(
		t,
		recorder,
		http.StatusUnauthorized,
		"UNAUTHORIZED",
	)
}

// Missing authentication configuration must fail closed.
func TestWorkerHandlerMissingAuthentication(t *testing.T) {
	handler := NewHandler(
		NewService(nil),
		nil,
	)

	recorder := executeWorkerRequest(
		handler,
		http.MethodGet,
		"/api/v1/workers",
		"",
	)

	assertWorkerAPIError(
		t,
		recorder,
		http.StatusUnauthorized,
		"UNAUTHORIZED",
	)
}

// Unsupported roles must not access worker records.
func TestWorkerHandlerRejectsUnknownRole(t *testing.T) {
	handler := newWorkerTestHandler(
		NewService(nil),
		1,
		"unknown",
	)

	recorder := executeWorkerRequest(
		handler,
		http.MethodGet,
		"/api/v1/workers",
		"",
	)

	assertWorkerAPIError(
		t,
		recorder,
		http.StatusForbidden,
		"FORBIDDEN",
	)
}

// Supervisors must not modify workers, wages or payments.
func TestWorkerHandlerSupervisorReadOnly(t *testing.T) {
	handler := newWorkerTestHandler(
		NewService(nil),
		2,
		"supervisor",
	)

	tests := []struct {
		method string
		path   string
	}{
		{http.MethodPost, "/api/v1/workers"},
		{http.MethodPut, "/api/v1/workers/1"},
		{http.MethodPatch, "/api/v1/workers/1/active"},
		{http.MethodPost, "/api/v1/events/1/workers"},
		{http.MethodPut, "/api/v1/event-workers/1"},
		{http.MethodPost, "/api/v1/event-workers/1/payments"},
		{http.MethodDelete, "/api/v1/workers/1"},
	}

	for _, tt := range tests {
		t.Run(tt.method+" "+tt.path, func(t *testing.T) {
			recorder := executeWorkerRequest(
				handler,
				tt.method,
				tt.path,
				"{}",
			)

			assertWorkerAPIError(
				t,
				recorder,
				http.StatusForbidden,
				"FORBIDDEN",
			)
		})
	}
}

// Test malformed JSON and unexpected fields.
func TestWorkerHandlerRejectsInvalidJSON(t *testing.T) {
	handler := newWorkerTestHandler(
		NewService(nil),
		1,
		"owner",
	)

	tests := []struct {
		name string
		body string
	}{
		{"empty body", ""},
		{"malformed JSON", `{"name":`},
		{"null body", `null`},
		{"array body", `[]`},
		{"unknown field", `{"name":"Ramesh","unknown":true}`},
		{"multiple objects", `{"name":"Ramesh"} {}`},
		{"trailing data", `{"name":"Ramesh"} invalid`},
		{"missing name", `{}`},
		{"empty name", `{"name":" "}`},
		{
			"oversized body",
			`{"name":"` + strings.Repeat("a", 20000) + `"}`,
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			recorder := executeWorkerRequest(
				handler,
				http.MethodPost,
				"/api/v1/workers",
				tt.body,
			)

			assertWorkerAPIError(
				t,
				recorder,
				http.StatusBadRequest,
				"INVALID_REQUEST",
			)
		})
	}
}

// Invalid identifiers must not reach the repository.
func TestWorkerHandlerRejectsInvalidIDs(t *testing.T) {
	handler := newWorkerTestHandler(
		NewService(nil),
		1,
		"owner",
	)

	paths := []string{
		"/api/v1/workers/0",
		"/api/v1/workers/-1",
		"/api/v1/workers/abc",
		"/api/v1/workers/+1",
		"/api/v1/workers/999999999999999999999",
		"/api/v1/events/abc/workers",
		"/api/v1/event-workers/0",
		"/api/v1/event-workers/abc/payments",
	}

	for _, path := range paths {
		t.Run(path, func(t *testing.T) {
			recorder := executeWorkerRequest(
				handler,
				http.MethodGet,
				path,
				"",
			)

			assertWorkerAPIError(
				t,
				recorder,
				http.StatusNotFound,
				"NOT_FOUND",
			)
		})
	}
}

// Unsupported HTTP methods should return 405.
func TestWorkerHandlerMethodNotAllowed(t *testing.T) {
	handler := newWorkerTestHandler(
		NewService(nil),
		1,
		"owner",
	)

	recorder := executeWorkerRequest(
		handler,
		http.MethodDelete,
		"/api/v1/workers/1",
		"",
	)

	assertWorkerAPIError(
		t,
		recorder,
		http.StatusMethodNotAllowed,
		"METHOD_NOT_ALLOWED",
	)

	if recorder.Header().Get("Allow") != "GET, PUT" {
		t.Error("incorrect Allow header")
	}
}

// Test required fields for complete profile updates
// and wage confirmation.
func TestWorkerHandlerRequiresUpdateFields(t *testing.T) {
	handler := newWorkerTestHandler(
		NewService(nil),
		1,
		"owner",
	)

	tests := []struct {
		name   string
		method string
		path   string
		body   string
	}{
		{
			"missing active status",
			http.MethodPut,
			"/api/v1/workers/1",
			`{"name":"Ramesh"}`,
		},
		{
			"missing activation value",
			http.MethodPatch,
			"/api/v1/workers/1/active",
			`{}`,
		},
		{
			"missing earned wage",
			http.MethodPut,
			"/api/v1/event-workers/1",
			`{"work_role":"Cook","agreed_wage":"1500"}`,
		},
		{
			"numeric earned wage",
			http.MethodPut,
			"/api/v1/event-workers/1",
			`{"work_role":"Cook","agreed_wage":"1500","earned_wage":1500}`,
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			recorder := executeWorkerRequest(
				handler,
				tt.method,
				tt.path,
				tt.body,
			)

			assertWorkerAPIError(
				t,
				recorder,
				http.StatusBadRequest,
				"INVALID_REQUEST",
			)
		})
	}
}

// Test successful worker registration.
func TestWorkerHandlerCreateSuccess(t *testing.T) {
	repo := &workerServiceTestRepository{
		createWorkerFunc: func(
			_ context.Context,
			name string,
			phone *string,
			role *string,
		) (Worker, error) {
			return Worker{
				ID:          1,
				Name:        name,
				Phone:       phone,
				DefaultRole: role,
				Active:      true,
			}, nil
		},
	}

	handler := newWorkerTestHandler(
		NewService(repo),
		1,
		"owner",
	)

	recorder := executeWorkerRequest(
		handler,
		http.MethodPost,
		"/api/v1/workers",
		`{
			"name":"Ramesh",
			"phone":"9876543210",
			"default_role":"Cook"
		}`,
	)

	if recorder.Code != http.StatusCreated {
		t.Fatalf(
			"unexpected response: %d %s",
			recorder.Code,
			recorder.Body.String(),
		)
	}

	var result struct {
		Data Worker `json:"data"`
	}

	if err := json.Unmarshal(
		recorder.Body.Bytes(),
		&result,
	); err != nil {
		t.Fatal(err)
	}

	if result.Data.ID != 1 ||
		result.Data.Name != "Ramesh" ||
		!result.Data.Active {
		t.Fatal("incorrect worker response")
	}

	if recorder.Header().Get("Content-Type") !=
		"application/json" {
		t.Error("incorrect content type")
	}
}

// workerHandlerReadRepository supports read-only tests.
type workerHandlerReadRepository struct {
	workerRepository
}

func (r *workerHandlerReadRepository) ListWorkers(
	_ context.Context,
	search string,
	activeOnly bool,
) ([]Worker, error) {
	return []Worker{
		{
			ID:     1,
			Name:   "Ramesh",
			Active: true,
		},
	}, nil
}

// Supervisors must be able to read worker information.
func TestWorkerHandlerSupervisorCanRead(t *testing.T) {
	repo := &workerHandlerReadRepository{}

	handler := newWorkerTestHandler(
		NewService(repo),
		2,
		"supervisor",
	)

	recorder := executeWorkerRequest(
		handler,
		http.MethodGet,
		"/api/v1/workers",
		"",
	)

	if recorder.Code != http.StatusOK {
		t.Fatalf(
			"unexpected response: %d %s",
			recorder.Code,
			recorder.Body.String(),
		)
	}

	var result struct {
		Data []Worker `json:"data"`
	}

	if err := json.Unmarshal(
		recorder.Body.Bytes(),
		&result,
	); err != nil {
		t.Fatal(err)
	}

	if len(result.Data) != 1 ||
		result.Data[0].Name != "Ramesh" {
		t.Fatal("incorrect worker list")
	}
}

// Invalid search filters must be rejected.
func TestWorkerHandlerInvalidSearchFilter(t *testing.T) {
	handler := newWorkerTestHandler(
		NewService(nil),
		1,
		"owner",
	)

	recorder := executeWorkerRequest(
		handler,
		http.MethodGet,
		"/api/v1/workers?active_only=invalid",
		"",
	)

	assertWorkerAPIError(
		t,
		recorder,
		http.StatusBadRequest,
		"INVALID_REQUEST",
	)
}

// Verify that payment recording uses the authenticated
// user's ID instead of a client-provided identity.
func TestWorkerHandlerPaymentUsesAuthenticatedUser(t *testing.T) {
	repo := &workerServiceTestRepository{
		recordPaymentFunc: func(
			_ context.Context,
			assignmentID int64,
			amount string,
			date string,
			method PaymentMethod,
			reference *string,
			requestID string,
			recordedBy int64,
		) (WorkerPayment, error) {
			if recordedBy != 42 {
				t.Fatalf(
					"expected recorder ID 42, got %d",
					recordedBy,
				)
			}

			return WorkerPayment{
				ID:            1,
				EventWorkerID: assignmentID,
				Amount:        amount,
				PaymentDate:   date,
				PaymentMethod: method,
				RequestID:     requestID,
				RecordedBy:    &recordedBy,
			}, nil
		},
	}

	service := NewService(repo)

	service.now = func() time.Time {
		return time.Date(
			2026, 12, 18,
			12, 0, 0, 0,
			time.UTC,
		)
	}

	handler := newWorkerTestHandler(
		service,
		42,
		"owner",
	)

	recorder := executeWorkerRequest(
		handler,
		http.MethodPost,
		"/api/v1/event-workers/10/payments",
		`{
			"amount":"500",
			"payment_date":"2026-12-18",
			"payment_method":"cash",
			"request_id":"`+testRequestID+`"
		}`,
	)

	if recorder.Code != http.StatusCreated {
		t.Fatalf(
			"unexpected response: %d %s",
			recorder.Code,
			recorder.Body.String(),
		)
	}

	var result struct {
		Data WorkerPayment `json:"data"`
	}

	if err := json.Unmarshal(
		recorder.Body.Bytes(),
		&result,
	); err != nil {
		t.Fatal(err)
	}

	if result.Data.RecordedBy == nil ||
		*result.Data.RecordedBy != 42 {
		t.Fatal("incorrect authenticated payment recorder")
	}

	if result.Data.Amount != "500.00" {
		t.Fatal("payment amount was not normalized")
	}
}

// Clients cannot impersonate another payment recorder.
func TestWorkerHandlerRejectsForgedRecorder(t *testing.T) {
	handler := newWorkerTestHandler(
		NewService(nil),
		1,
		"owner",
	)

	recorder := executeWorkerRequest(
		handler,
		http.MethodPost,
		"/api/v1/event-workers/10/payments",
		`{
			"amount":"500",
			"payment_date":"2026-12-18",
			"payment_method":"cash",
			"request_id":"`+testRequestID+`",
			"recorded_by":999
		}`,
	)

	assertWorkerAPIError(
		t,
		recorder,
		http.StatusBadRequest,
		"INVALID_REQUEST",
	)
}

// Test business-error mapping.
func TestWorkerHandlerErrorMapping(t *testing.T) {
	tests := []struct {
		err    error
		status int
		code   string
	}{
		{
			ErrWorkerNotFound,
			http.StatusNotFound,
			"NOT_FOUND",
		},
		{
			ErrEventNotFound,
			http.StatusNotFound,
			"NOT_FOUND",
		},
		{
			ErrAssignmentNotFound,
			http.StatusNotFound,
			"NOT_FOUND",
		},
		{
			ErrInvalidInput,
			http.StatusBadRequest,
			"INVALID_REQUEST",
		},
		{
			ErrInvalidAmount,
			http.StatusBadRequest,
			"INVALID_REQUEST",
		},
		{
			ErrDuplicateAssignment,
			http.StatusConflict,
			"CONFLICT",
		},
		{
			ErrInactiveWorker,
			http.StatusConflict,
			"CONFLICT",
		},
		{
			ErrWageNotConfirmed,
			http.StatusConflict,
			"CONFLICT",
		},
		{
			ErrOverpayment,
			http.StatusConflict,
			"CONFLICT",
		},
		{
			ErrPaymentConflict,
			http.StatusConflict,
			"CONFLICT",
		},
		{
			ErrWageBelowPaid,
			http.StatusConflict,
			"CONFLICT",
		},
		{
			errors.New("unexpected database error"),
			http.StatusInternalServerError,
			"INTERNAL_ERROR",
		},
	}

	for _, tt := range tests {
		t.Run(tt.err.Error(), func(t *testing.T) {
			recorder := httptest.NewRecorder()

			writeWorkerError(recorder, tt.err)

			assertWorkerAPIError(
				t,
				recorder,
				tt.status,
				tt.code,
			)
		})
	}
}

// Internal database details must not leak to clients.
func TestWorkerHandlerHidesInternalErrors(t *testing.T) {
	recorder := httptest.NewRecorder()

	writeWorkerError(
		recorder,
		errors.New("private database diagnostic details"),
	)

	assertWorkerAPIError(
		t,
		recorder,
		http.StatusInternalServerError,
		"INTERNAL_ERROR",
	)

	if strings.Contains(
		recorder.Body.String(),
		"private database diagnostic details",
	) {
		t.Fatal("internal error details leaked")
	}
}
