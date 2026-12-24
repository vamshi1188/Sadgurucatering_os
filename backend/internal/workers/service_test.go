package workers

import (
	"context"
	"errors"
	"strings"
	"testing"
	"time"
)

// Test monetary validation and normalization.
func TestValidateMoney(t *testing.T) {
	tests := []struct {
		name      string
		input     string
		allowZero bool
		expected  string
		valid     bool
	}{
		{"integer", "1500", false, "1500.00", true},
		{"one decimal", "1500.5", false, "1500.50", true},
		{"two decimals", "1500.75", false, "1500.75", true},
		{"leading zeros", "000500", false, "500.00", true},
		{"whitespace", " 500 ", false, "500.00", true},
		{"small amount", "0.01", false, "0.01", true},
		{"zero wage", "0", true, "0.00", true},
		{"zero payment", "0", false, "", false},
		{"zero decimal payment", "0.00", false, "", false},
		{"negative", "-500", false, "", false},
		{"excess precision", "500.123", false, "", false},
		{"empty", "", false, "", false},
		{"letters", "abc", false, "", false},
		{"NaN", "NaN", false, "", false},
		{"infinity", "Infinity", false, "", false},
		{"scientific notation", "1e3", false, "", false},
		{"comma separator", "1,500", false, "", false},
		{"maximum amount", "9999999999.99", false, "9999999999.99", true},
		{"overflow", "10000000000", false, "", false},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			result, err := validateMoney(
				tt.input,
				"amount",
				tt.allowZero,
			)

			if tt.valid {
				if err != nil {
					t.Fatalf("unexpected error: %v", err)
				}

				if result != tt.expected {
					t.Errorf(
						"expected %q, got %q",
						tt.expected,
						result,
					)
				}
				return
			}

			if !errors.Is(err, ErrInvalidAmount) {
				t.Errorf(
					"expected ErrInvalidAmount, got %v",
					err,
				)
			}
		})
	}
}

// Test payment dates using Indian business-day boundaries.
func TestValidatePaymentDate(t *testing.T) {
	now := time.Date(
		2026, 12, 18,
		20, 0, 0, 0,
		time.UTC,
	)

	// At this UTC time, the date in India is December 19.
	tests := []struct {
		name  string
		input string
		valid bool
	}{
		{"today in India", "2026-12-19", true},
		{"previous day", "2026-12-18", true},
		{"historical payment", "2026-10-01", true},
		{"valid leap day", "2024-02-29", true},
		{"future date", "2026-12-20", false},
		{"invalid leap day", "2026-02-29", false},
		{"invalid month", "2026-13-01", false},
		{"invalid day", "2026-12-32", false},
		{"incorrect format", "18-12-2026", false},
		{"year zero", "0000-01-01", false},
		{"empty date", "", false},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			result, err := validatePaymentDate(
				tt.input,
				now,
			)

			if tt.valid {
				if err != nil {
					t.Fatalf("unexpected error: %v", err)
				}

				if result != tt.input {
					t.Errorf(
						"expected %q, got %q",
						tt.input,
						result,
					)
				}
				return
			}

			if !errors.Is(err, ErrInvalidInput) {
				t.Errorf(
					"expected ErrInvalidInput, got %v",
					err,
				)
			}
		})
	}
}

// Test payment request identifiers.
func TestValidateRequestID(t *testing.T) {
	tests := []struct {
		name     string
		input    string
		expected string
		valid    bool
	}{
		{
			"valid UUID",
			testRequestID,
			testRequestID,
			true,
		},
		{
			"uppercase UUID",
			strings.ToUpper(testRequestID),
			testRequestID,
			true,
		},
		{
			"whitespace",
			" " + testRequestID + " ",
			testRequestID,
			true,
		},
		{
			"zero UUID",
			"00000000-0000-0000-0000-000000000000",
			"",
			false,
		},
		{
			"invalid UUID",
			"payment-123",
			"",
			false,
		},
		{
			"empty UUID",
			"",
			"",
			false,
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			result, err := validateRequestID(tt.input)

			if tt.valid {
				if err != nil {
					t.Fatalf("unexpected error: %v", err)
				}

				if result != tt.expected {
					t.Errorf(
						"expected %q, got %q",
						tt.expected,
						result,
					)
				}
				return
			}

			if !errors.Is(err, ErrInvalidInput) {
				t.Errorf(
					"expected ErrInvalidInput, got %v",
					err,
				)
			}
		})
	}
}

// Test supported payment methods.
func TestPaymentMethodValid(t *testing.T) {
	tests := []struct {
		method PaymentMethod
		valid  bool
	}{
		{MethodCash, true},
		{MethodUPI, true},
		{MethodBankTransfer, true},
		{MethodOther, true},
		{PaymentMethod("invalid"), false},
		{PaymentMethod(""), false},
	}

	for _, tt := range tests {
		if tt.method.Valid() != tt.valid {
			t.Errorf(
				"unexpected validation result for %q",
				tt.method,
			)
		}
	}
}

// Test required text including Telugu characters.
func TestValidateRequiredText(t *testing.T) {
	tests := []struct {
		name     string
		input    string
		expected string
		valid    bool
	}{
		{"normal name", "Ramesh", "Ramesh", true},
		{"trimmed name", " Ramesh ", "Ramesh", true},
		{"Telugu name", "రమేష్", "రమేష్", true},
		{"empty name", "", "", false},
		{"whitespace only", "   ", "", false},
		{"invalid character", "Ram\x00esh", "", false},
		{"too long", strings.Repeat("a", 151), "", false},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			result, err := validateRequiredText(
				tt.input,
				"name",
				150,
			)

			if tt.valid {
				if err != nil {
					t.Fatal(err)
				}

				if result != tt.expected {
					t.Errorf(
						"expected %q, got %q",
						tt.expected,
						result,
					)
				}
				return
			}

			if !errors.Is(err, ErrInvalidInput) {
				t.Errorf(
					"expected ErrInvalidInput, got %v",
					err,
				)
			}
		})
	}
}

// Test optional text normalization.
func TestValidateOptionalText(t *testing.T) {
	result, err := validateOptionalText(nil, "notes", 500)

	if err != nil || result != nil {
		t.Fatal("nil optional text should be accepted")
	}

	empty := "   "

	result, err = validateOptionalText(
		&empty,
		"notes",
		500,
	)

	if err != nil || result != nil {
		t.Fatal("blank optional text should become nil")
	}

	notes := " Worked evening shift "

	result, err = validateOptionalText(
		&notes,
		"notes",
		500,
	)

	if err != nil ||
		result == nil ||
		*result != "Worked evening shift" {
		t.Fatal("optional text was not normalized")
	}

	tooLong := strings.Repeat("a", 501)

	_, err = validateOptionalText(
		&tooLong,
		"notes",
		500,
	)

	if !errors.Is(err, ErrInvalidInput) {
		t.Fatal("oversized optional text should be rejected")
	}
}

// Invalid requests must be rejected before repository access.
func TestServiceRejectsInvalidWorker(t *testing.T) {
	service := NewService(nil)

	_, err := service.CreateWorker(
		context.Background(),
		CreateWorkerInput{
			Name: "",
		},
	)

	if !errors.Is(err, ErrInvalidInput) {
		t.Fatalf("expected invalid input, got %v", err)
	}
}

func TestServiceRejectsInvalidAssignment(t *testing.T) {
	service := NewService(nil)

	_, err := service.AssignWorker(
		context.Background(),
		1,
		AssignWorkerInput{
			WorkerID:   5,
			WorkRole:   "Cook",
			AgreedWage: "-1500",
		},
	)

	if !errors.Is(err, ErrInvalidAmount) {
		t.Fatalf("expected invalid amount, got %v", err)
	}
}

func TestServiceRejectsInvalidEarnedWage(t *testing.T) {
	service := NewService(nil)
	earnedWage := "1500.123"

	_, err := service.UpdateEventWorker(
		context.Background(),
		10,
		UpdateEventWorkerInput{
			WorkRole:   "Cook",
			AgreedWage: "1500",
			EarnedWage: &earnedWage,
		},
	)

	if !errors.Is(err, ErrInvalidAmount) {
		t.Fatalf("expected invalid amount, got %v", err)
	}
}

func TestServiceRejectsInvalidPayment(t *testing.T) {
	service := NewService(nil)

	service.now = func() time.Time {
		return time.Date(
			2026, 12, 18,
			12, 0, 0, 0,
			time.UTC,
		)
	}

	tests := []struct {
		name          string
		amount        string
		date          string
		method        PaymentMethod
		requestID     string
		expectedError error
	}{
		{
			"zero payment",
			"0",
			"2026-12-18",
			MethodCash,
			testRequestID,
			ErrInvalidAmount,
		},
		{
			"future payment",
			"500",
			"2026-12-20",
			MethodCash,
			testRequestID,
			ErrInvalidInput,
		},
		{
			"invalid method",
			"500",
			"2026-12-18",
			PaymentMethod("invalid"),
			testRequestID,
			ErrInvalidInput,
		},
		{
			"invalid request ID",
			"500",
			"2026-12-18",
			MethodUPI,
			"invalid-id",
			ErrInvalidInput,
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			_, err := service.RecordPayment(
				context.Background(),
				10,
				RecordPaymentInput{
					Amount:        tt.amount,
					PaymentDate:   tt.date,
					PaymentMethod: tt.method,
					RequestID:     tt.requestID,
				},
				1,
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

// A lightweight repository stub for testing successful
// service calls without a real database.
type workerServiceTestRepository struct {
	workerRepository

	createWorkerFunc func(
		context.Context,
		string,
		*string,
		*string,
	) (Worker, error)

	recordPaymentFunc func(
		context.Context,
		int64,
		string,
		string,
		PaymentMethod,
		*string,
		string,
		int64,
	) (WorkerPayment, error)
}

func (r *workerServiceTestRepository) CreateWorker(
	ctx context.Context,
	name string,
	phone *string,
	role *string, address *string,
) (Worker, error) {
	return r.createWorkerFunc(
		ctx,
		name,
		phone,
		role,
	)
}

func (r *workerServiceTestRepository) RecordPayment(
	ctx context.Context,
	assignmentID int64,
	amount string,
	date string,
	method PaymentMethod,
	reference *string,
	requestID string,
	recordedBy int64, _ *string,
) (WorkerPayment, error) {
	return r.recordPaymentFunc(
		ctx,
		assignmentID,
		amount,
		date,
		method,
		reference,
		requestID,
		recordedBy,
	)
}

// Verify that normalized worker information reaches
// the repository.
func TestServiceCreateWorkerSuccess(t *testing.T) {
	repo := &workerServiceTestRepository{
		createWorkerFunc: func(
			_ context.Context,
			name string,
			phone *string,
			role *string,
		) (Worker, error) {
			if name != "Ramesh" {
				t.Fatalf("unexpected name: %q", name)
			}

			if phone == nil || *phone != "9876543210" {
				t.Fatal("phone was not normalized")
			}

			if role == nil || *role != "Cook" {
				t.Fatal("role was not normalized")
			}

			return Worker{
				ID:          1,
				Name:        name,
				Phone:       phone,
				DefaultRole: role,
				Active:      true,
			}, nil
		},
	}

	service := NewService(repo)

	phone := " 9876543210 "
	role := " Cook "

	worker, err := service.CreateWorker(
		context.Background(),
		CreateWorkerInput{
			Name:        " Ramesh ",
			Phone:       &phone,
			DefaultRole: &role,
		},
	)

	if err != nil {
		t.Fatal(err)
	}

	if worker.ID != 1 || !worker.Active {
		t.Fatal("incorrect worker returned")
	}
}

// Verify payment normalization before database access.
func TestServiceRecordPaymentSuccess(t *testing.T) {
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
			if assignmentID != 10 ||
				amount != "500.50" ||
				date != "2026-12-18" ||
				method != MethodUPI ||
				requestID != testRequestID ||
				recordedBy != 1 {
				t.Fatal("incorrect normalized payment details")
			}

			if reference == nil || *reference != "TEST123" {
				t.Fatal("payment reference was not normalized")
			}

			return WorkerPayment{
				ID:               1,
				EventWorkerID:    assignmentID,
				Amount:           amount,
				PaymentDate:      date,
				PaymentMethod:    method,
				PaymentReference: reference,
				RequestID:        requestID,
				RecordedBy:       &recordedBy,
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

	reference := " TEST123 "

	payment, err := service.RecordPayment(
		context.Background(),
		10,
		RecordPaymentInput{
			Amount:           " 500.5 ",
			PaymentDate:      "2026-12-18",
			PaymentMethod:    PaymentMethod(" UPI "),
			PaymentReference: &reference,
			RequestID:        strings.ToUpper(testRequestID),
		},
		1,
	)

	if err != nil {
		t.Fatal(err)
	}

	if payment.ID != 1 || payment.Amount != "500.50" {
		t.Fatal("incorrect payment returned")
	}
}
