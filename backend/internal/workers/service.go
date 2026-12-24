package workers

import (
	"context"
	"fmt"
	"regexp"
	"strings"
	"time"
	"unicode/utf8"
)

var (
	workerMoneyPattern = regexp.MustCompile(
		`^[0-9]{1,10}(\.[0-9]{1,2})?$`,
	)

	workerUUIDPattern = regexp.MustCompile(
		`^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$`,
	)

	workerBusinessLocation = time.FixedZone(
		"IST",
		5*60*60+30*60,
	)
)

// workerRepository defines the database operations
// required by the worker service.
type workerRepository interface {
	servingRepository
	RemoveAssignment(context.Context, int64) error
	Report(context.Context, reportQuery) (any, error)
	CreateWorker(
		context.Context, string, *string, *string, *string,
	) (Worker, error)

	ListWorkers(
		context.Context, string, bool,
	) ([]Worker, error)

	GetWorkerByID(
		context.Context, int64,
	) (Worker, error)

	UpdateWorker(
		context.Context, int64, string,
		*string, *string, bool, *string, bool,
	) (Worker, error)

	SetWorkerActive(
		context.Context, int64, bool,
	) (Worker, error)

	AssignWorker(
		context.Context, int64, int64,
		string, string, *string,
	) (EventWorker, error)

	GetEventWorkerByID(
		context.Context, int64,
	) (EventWorker, error)

	UpdateEventWorker(
		context.Context, int64, string,
		string, *string, *string,
	) (EventWorker, error)

	GetEventWorkerSummary(
		context.Context, int64,
	) (EventWorkerSummary, error)

	RecordPayment(
		context.Context, int64, string,
		string, PaymentMethod, *string,
		string, int64, *string,
	) (WorkerPayment, error)

	ListWorkerPayments(
		context.Context, int64,
	) ([]WorkerPayment, error)
}

// Service manages worker-related business logic.
type Service struct {
	repository workerRepository
	now        func() time.Time
}

// NewService creates a worker service.
func NewService(repository workerRepository) *Service {
	return &Service{
		repository: repository,
		now:        time.Now,
	}
}

// Verify repository compatibility at compile time.
var _ workerRepository = (*Repository)(nil)

// CreateWorkerInput represents worker registration data.
type CreateWorkerInput struct {
	Name        string  `json:"name"`
	Phone       *string `json:"phone"`
	DefaultRole *string `json:"default_role"`
	Address     *string `json:"address"`
}

// UpdateWorkerInput represents a complete profile update.
type UpdateWorkerInput struct {
	Name        string  `json:"name"`
	Phone       *string `json:"phone"`
	DefaultRole *string `json:"default_role"`
	Address     *string `json:"address"`
	Active      bool    `json:"active"`
}

// AssignWorkerInput represents a new event assignment.
type AssignWorkerInput struct {
	WorkerID   int64   `json:"worker_id"`
	WorkRole   string  `json:"work_role"`
	AgreedWage string  `json:"agreed_wage"`
	Notes      *string `json:"notes"`
}

// UpdateEventWorkerInput represents assignment changes.
type UpdateEventWorkerInput struct {
	WorkRole   string  `json:"work_role"`
	AgreedWage string  `json:"agreed_wage"`
	EarnedWage *string `json:"earned_wage"`
	Notes      *string `json:"notes"`
}

// RecordPaymentInput represents a wage payment request.
type RecordPaymentInput struct {
	Payer            *string       `json:"payer"`
	Amount           string        `json:"amount"`
	PaymentDate      string        `json:"payment_date"`
	PaymentMethod    PaymentMethod `json:"payment_method"`
	PaymentReference *string       `json:"payment_reference"`
	RequestID        string        `json:"request_id"`
}

// validateRequiredText trims and validates required text.
func validateRequiredText(
	value string,
	field string,
	maxLength int,
) (string, error) {
	value = strings.TrimSpace(value)

	if value == "" {
		return "", fmt.Errorf(
			"%w: %s is required",
			ErrInvalidInput,
			field,
		)
	}

	if !utf8.ValidString(value) ||
		strings.ContainsRune(value, '\x00') ||
		utf8.RuneCountInString(value) > maxLength {
		return "", fmt.Errorf(
			"%w: %s contains invalid text or exceeds %d characters",
			ErrInvalidInput,
			field,
			maxLength,
		)
	}

	return value, nil
}

// validateOptionalText normalizes empty optional fields
// to nil and validates non-empty values.
func validateOptionalText(
	value *string,
	field string,
	maxLength int,
) (*string, error) {
	if value == nil {
		return nil, nil
	}

	normalized := strings.TrimSpace(*value)

	if normalized == "" {
		return nil, nil
	}

	normalized, err := validateRequiredText(
		normalized,
		field,
		maxLength,
	)
	if err != nil {
		return nil, err
	}

	return &normalized, nil
}

// validateMoney validates decimal monetary values
// without using floating-point arithmetic.
func validateMoney(
	value string,
	field string,
	allowZero bool,
) (string, error) {
	value = strings.TrimSpace(value)

	if !workerMoneyPattern.MatchString(value) {
		return "", fmt.Errorf(
			"%w: %s must contain up to 10 integer digits and 2 decimal places",
			ErrInvalidAmount,
			field,
		)
	}

	parts := strings.SplitN(value, ".", 2)

	whole := strings.TrimLeft(parts[0], "0")
	if whole == "" {
		whole = "0"
	}

	fraction := "00"

	if len(parts) == 2 {
		fraction = parts[1]

		if len(fraction) == 1 {
			fraction += "0"
		}
	}

	normalized := whole + "." + fraction

	if !allowZero && normalized == "0.00" {
		return "", fmt.Errorf(
			"%w: %s must be greater than zero",
			ErrInvalidAmount,
			field,
		)
	}

	return normalized, nil
}

// validatePaymentDate validates a payment date using
// Indian business-day boundaries.
func validatePaymentDate(
	value string,
	now time.Time,
) (string, error) {
	value = strings.TrimSpace(value)

	parsed, err := time.Parse("2006-01-02", value)
	if err != nil ||
		parsed.Year() < 1 ||
		parsed.Format("2006-01-02") != value {
		return "", fmt.Errorf(
			"%w: payment_date must be a valid YYYY-MM-DD date",
			ErrInvalidInput,
		)
	}

	today := now.In(workerBusinessLocation).
		Format("2006-01-02")

	if value > today {
		return "", fmt.Errorf(
			"%w: payment date cannot be in the future",
			ErrInvalidInput,
		)
	}

	return value, nil
}

// validateRequestID validates payment retry identifiers.
func validateRequestID(value string) (string, error) {
	value = strings.ToLower(strings.TrimSpace(value))

	if !workerUUIDPattern.MatchString(value) ||
		value == "00000000-0000-0000-0000-000000000000" {
		return "", fmt.Errorf(
			"%w: request_id must be a valid non-zero UUID",
			ErrInvalidInput,
		)
	}

	return value, nil
}

// CreateWorker registers a reusable worker profile.
func (s *Service) CreateWorker(
	ctx context.Context,
	input CreateWorkerInput,
) (Worker, error) {
	name, err := validateRequiredText(
		input.Name, "name", 150,
	)
	if err != nil {
		return Worker{}, err
	}

	phone, err := validateOptionalText(
		input.Phone, "phone", 30,
	)
	if err != nil {
		return Worker{}, err
	}

	role, err := validateOptionalText(
		input.DefaultRole, "default_role", 80,
	)
	if err != nil {
		return Worker{}, err
	}

	address, err := validateOptionalText(input.Address, "address", 500)
	if err != nil {
		return Worker{}, err
	}
	return s.repository.CreateWorker(
		ctx,
		name,
		phone,
		role, address,
	)
}

// ListWorkers retrieves searchable worker profiles.
func (s *Service) ListWorkers(
	ctx context.Context,
	search string,
	activeOnly bool,
) ([]Worker, error) {
	search = strings.TrimSpace(search)

	if !utf8.ValidString(search) ||
		strings.ContainsRune(search, '\x00') ||
		utf8.RuneCountInString(search) > 150 {
		return nil, fmt.Errorf(
			"%w: invalid search text",
			ErrInvalidInput,
		)
	}

	return s.repository.ListWorkers(
		ctx,
		search,
		activeOnly,
	)
}

// GetWorkerByID retrieves a worker profile.
func (s *Service) GetWorkerByID(
	ctx context.Context,
	id int64,
) (Worker, error) {
	if id <= 0 {
		return Worker{}, ErrInvalidInput
	}

	return s.repository.GetWorkerByID(ctx, id)
}

// UpdateWorker updates a complete worker profile.
func (s *Service) UpdateWorker(
	ctx context.Context,
	id int64,
	input UpdateWorkerInput,
) (Worker, error) {
	if id <= 0 {
		return Worker{}, ErrInvalidInput
	}

	name, err := validateRequiredText(
		input.Name, "name", 150,
	)
	if err != nil {
		return Worker{}, err
	}

	phone, err := validateOptionalText(
		input.Phone, "phone", 30,
	)
	if err != nil {
		return Worker{}, err
	}

	role, err := validateOptionalText(
		input.DefaultRole, "default_role", 80,
	)
	if err != nil {
		return Worker{}, err
	}

	address, err := validateOptionalText(input.Address, "address", 500)
	if err != nil {
		return Worker{}, err
	}
	return s.repository.UpdateWorker(
		ctx,
		id,
		name,
		phone,
		role,
		input.Active, address, input.Address != nil,
	)
}

// SetWorkerActive changes the worker's active status.
func (s *Service) SetWorkerActive(
	ctx context.Context,
	id int64,
	active bool,
) (Worker, error) {
	if id <= 0 {
		return Worker{}, ErrInvalidInput
	}

	return s.repository.SetWorkerActive(
		ctx,
		id,
		active,
	)
}

// AssignWorker assigns a registered worker to an event.
func (s *Service) AssignWorker(
	ctx context.Context,
	eventID int64,
	input AssignWorkerInput,
) (EventWorker, error) {
	if eventID <= 0 || input.WorkerID <= 0 {
		return EventWorker{}, ErrInvalidInput
	}

	role, err := validateRequiredText(
		input.WorkRole, "work_role", 80,
	)
	if err != nil {
		return EventWorker{}, err
	}

	wage, err := validateMoney(
		input.AgreedWage, "agreed_wage", true,
	)
	if err != nil {
		return EventWorker{}, err
	}

	notes, err := validateOptionalText(
		input.Notes, "notes", 500,
	)
	if err != nil {
		return EventWorker{}, err
	}

	return s.repository.AssignWorker(
		ctx,
		eventID,
		input.WorkerID,
		role,
		wage,
		notes,
	)
}

// GetEventWorkerByID retrieves a worker assignment.
func (s *Service) GetEventWorkerByID(
	ctx context.Context,
	assignmentID int64,
) (EventWorker, error) {
	if assignmentID <= 0 {
		return EventWorker{}, ErrInvalidInput
	}

	return s.repository.GetEventWorkerByID(
		ctx,
		assignmentID,
	)
}

// UpdateEventWorker updates assignment details
// and confirms or corrects earned wages.
func (s *Service) UpdateEventWorker(
	ctx context.Context,
	assignmentID int64,
	input UpdateEventWorkerInput,
) (EventWorker, error) {
	if assignmentID <= 0 {
		return EventWorker{}, ErrInvalidInput
	}

	role, err := validateRequiredText(
		input.WorkRole, "work_role", 80,
	)
	if err != nil {
		return EventWorker{}, err
	}

	agreedWage, err := validateMoney(
		input.AgreedWage, "agreed_wage", true,
	)
	if err != nil {
		return EventWorker{}, err
	}

	var earnedWage *string

	if input.EarnedWage != nil {
		normalized, err := validateMoney(
			*input.EarnedWage,
			"earned_wage",
			true,
		)
		if err != nil {
			return EventWorker{}, err
		}

		earnedWage = &normalized
	}

	notes, err := validateOptionalText(
		input.Notes, "notes", 500,
	)
	if err != nil {
		return EventWorker{}, err
	}

	return s.repository.UpdateEventWorker(
		ctx,
		assignmentID,
		role,
		agreedWage,
		earnedWage,
		notes,
	)
}

// GetEventWorkerSummary retrieves event-wise wage totals.
func (s *Service) GetEventWorkerSummary(
	ctx context.Context,
	eventID int64,
) (EventWorkerSummary, error) {
	if eventID <= 0 {
		return EventWorkerSummary{}, ErrInvalidInput
	}

	return s.repository.GetEventWorkerSummary(
		ctx,
		eventID,
	)
}

// RecordPayment validates and records a wage payment.
func (s *Service) RecordPayment(
	ctx context.Context,
	assignmentID int64,
	input RecordPaymentInput,
	recordedBy int64,
) (WorkerPayment, error) {
	return s.pay(ctx, assignmentID, input, recordedBy, false)
}

func (s *Service) pay(ctx context.Context, assignmentID int64, input RecordPaymentInput, recordedBy int64, serving bool) (WorkerPayment, error) {
	if input.Payer != nil && *input.Payer != "me" && *input.Payer != "dad" {
		return WorkerPayment{}, ErrInvalidInput
	}
	if assignmentID <= 0 || recordedBy <= 0 {
		return WorkerPayment{}, ErrInvalidInput
	}

	amount, err := validateMoney(
		input.Amount, "amount", false,
	)
	if err != nil {
		return WorkerPayment{}, err
	}

	date, err := validatePaymentDate(
		input.PaymentDate,
		s.now(),
	)
	if err != nil {
		return WorkerPayment{}, err
	}

	method := PaymentMethod(
		strings.ToLower(
			strings.TrimSpace(
				string(input.PaymentMethod),
			),
		),
	)

	if !method.Valid() {
		return WorkerPayment{}, fmt.Errorf(
			"%w: unsupported payment method",
			ErrInvalidInput,
		)
	}

	reference, err := validateOptionalText(
		input.PaymentReference,
		"payment_reference",
		150,
	)
	if err != nil {
		return WorkerPayment{}, err
	}

	requestID, err := validateRequestID(
		input.RequestID,
	)
	if err != nil {
		return WorkerPayment{}, err
	}

	if serving {
		return s.repository.payServing(ctx, assignmentID, RecordPaymentInput{Payer: input.Payer, Amount: amount, PaymentDate: date, PaymentMethod: method, PaymentReference: reference, RequestID: requestID}, recordedBy)
	}
	return s.repository.RecordPayment(
		ctx,
		assignmentID,
		amount,
		date,
		method,
		reference,
		requestID,
		recordedBy, input.Payer,
	)
}

// ListWorkerPayments retrieves payment history.
func (s *Service) ListWorkerPayments(
	ctx context.Context,
	assignmentID int64,
) ([]WorkerPayment, error) {
	if assignmentID <= 0 {
		return nil, ErrInvalidInput
	}

	return s.repository.ListWorkerPayments(
		ctx,
		assignmentID,
	)
}

func (s *Service) RemoveAssignment(ctx context.Context, id int64) error {
	if id <= 0 {
		return ErrInvalidInput
	}
	return s.repository.RemoveAssignment(ctx, id)
}
