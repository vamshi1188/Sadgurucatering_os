package workers

import "time"

// PaymentStatus represents the settlement status
// of a worker's event wages.
type PaymentStatus string

const (
	StatusNotConfirmed PaymentStatus = "not_confirmed"
	StatusUnpaid       PaymentStatus = "unpaid"
	StatusPartial      PaymentStatus = "partial"
	StatusPaid         PaymentStatus = "paid"
)

// PaymentMethod represents how a worker was paid.
type PaymentMethod string

const (
	MethodCash         PaymentMethod = "cash"
	MethodUPI          PaymentMethod = "upi"
	MethodBankTransfer PaymentMethod = "bank_transfer"
	MethodOther        PaymentMethod = "other"
)

// Valid checks whether the payment method is supported.
func (m PaymentMethod) Valid() bool {
	switch m {
	case MethodCash,
		MethodUPI,
		MethodBankTransfer,
		MethodOther:
		return true
	default:
		return false
	}
}

// Worker represents a reusable worker profile.
type Worker struct {
	ID          int64     `json:"id"`
	Name        string    `json:"name"`
	Phone       *string   `json:"phone"`
	Address     *string   `json:"address"`
	DefaultRole *string   `json:"default_role"`
	Active      bool      `json:"active"`
	CreatedAt   time.Time `json:"created_at"`
	UpdatedAt   time.Time `json:"updated_at"`
}

// EventWorker represents a worker assigned to an event.
type EventWorker struct {
	ID            int64         `json:"id"`
	EventID       int64         `json:"event_id"`
	WorkerID      int64         `json:"worker_id"`
	WorkerName    string        `json:"worker_name"`
	WorkRole      string        `json:"work_role"`
	AgreedWage    string        `json:"agreed_wage"`
	EarnedWage    *string       `json:"earned_wage"`
	PaidAmount    string        `json:"paid_amount"`
	PendingAmount *string       `json:"pending_amount"`
	PaymentStatus PaymentStatus `json:"payment_status"`
	Notes         *string       `json:"notes"`
	CreatedAt     time.Time     `json:"created_at"`
	UpdatedAt     time.Time     `json:"updated_at"`
}

// WorkerPayment represents an individual wage payment.
type WorkerPayment struct {
	GroupID          int64         `json:"group_id,omitempty"`
	Payer            *string       `json:"payer,omitempty"`
	ID               int64         `json:"id"`
	EventWorkerID    int64         `json:"event_worker_id,omitempty"`
	Amount           string        `json:"amount"`
	PaymentDate      string        `json:"payment_date"`
	PaymentMethod    PaymentMethod `json:"payment_method"`
	PaymentReference *string       `json:"payment_reference"`
	RequestID        string        `json:"request_id"`
	RecordedBy       *int64        `json:"recorded_by"`
	CreatedAt        time.Time     `json:"created_at"`
}

// EventWorkerSummary represents the consolidated
// worker and wage information for an event.
type EventWorkerSummary struct {
	EventID              int64         `json:"event_id"`
	TotalWorkers         int           `json:"total_workers"`
	TotalAgreedWages     string        `json:"total_agreed_wages"`
	TotalEarnedWages     string        `json:"total_earned_wages"`
	TotalPaid            string        `json:"total_paid"`
	TotalPending         string        `json:"total_pending"`
	UnconfirmedWorkers   int           `json:"unconfirmed_workers"`
	UnpaidWorkers        int           `json:"unpaid_workers"`
	PartiallyPaidWorkers int           `json:"partially_paid_workers"`
	FullyPaidWorkers     int           `json:"fully_paid_workers"`
	Workers              []EventWorker `json:"workers"`
}
