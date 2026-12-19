package workers

import (
	"time"

	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/response"
)

type reportRange struct {
	Period string  `json:"period"`
	From   *string `json:"from"`
	To     *string `json:"to"`
}

type reportQuery struct {
	reportRange
	Kind, Today, Search, Filter, Sort string
	WorkerID                          int64
	Page, Size                        int
}

// Assignment metrics are selected by event date. Cash is selected independently.
type WageMetrics struct {
	AssignedEvents         int     `json:"assigned_events"`
	WorkedEvents           int     `json:"worked_events"`
	Assignments            int     `json:"assignments"`
	ConfirmedAssignments   int     `json:"confirmed_assignments"`
	UnconfirmedAssignments int     `json:"unconfirmed_assignments"`
	AssignedWorkers        int     `json:"assigned_workers"`
	WorkedWorkers          int     `json:"worked_workers"`
	AgreedWages            string  `json:"agreed_wages"`
	UnconfirmedAgreed      string  `json:"unconfirmed_agreed_wages"`
	EarnedWages            string  `json:"earned_wages"`
	AllocatedPaid          string  `json:"allocated_paid_amount"`
	Outstanding            string  `json:"outstanding_amount"`
	CashPaid               string  `json:"cash_paid_in_period"`
	AllOutstanding         string  `json:"all_time_outstanding_amount"`
	Average                string  `json:"average_earned_wage"`
	Highest                string  `json:"highest_earned_wage"`
	Unpaid                 int     `json:"unpaid_assignments"`
	Partial                int     `json:"partial_assignments"`
	Oldest                 *string `json:"oldest_outstanding_date"`
}

type PeriodEarnings struct {
	Today    string `json:"today"`
	Week     string `json:"this_week"`
	Month    string `json:"this_month"`
	Year     string `json:"this_year"`
	Lifetime string `json:"all_time"`
}

type WorkforceSummary struct {
	WageCost string         `json:"wage_cost"`
	Earnings PeriodEarnings `json:"earnings_by_period"`
	reportRange
	WageMetrics
	Worker   *Worker `json:"worker,omitempty"`
	Total    int     `json:"total_workers"`
	Active   int     `json:"active_workers"`
	Inactive int     `json:"inactive_workers"`
}

type WorkerRow struct {
	Worker Worker `json:"worker"`
	WageMetrics
	LatestTitle *string `json:"latest_event_title"`
	LatestDate  *string `json:"latest_event_date"`
	LatestCost  *string `json:"latest_event_cost"`
	Rank        int     `json:"rank,omitempty"`
}

type AssignmentHistory struct {
	EventWorker
	Title        string    `json:"event_title"`
	Date         string    `json:"event_date"`
	Venue        string    `json:"venue"`
	Status       string    `json:"event_status"`
	LastActivity time.Time `json:"last_activity_at"`
}

type PaymentHistory struct {
	WorkerPayment
	EventID int64  `json:"event_id"`
	Title   string `json:"event_title"`
}

type ReportPage[T any] struct {
	reportRange
	Items      []T                 `json:"items"`
	Pagination response.Pagination `json:"pagination"`
}

type EarningsBucket struct {
	Start  string `json:"start"`
	Earned string `json:"earned_wages"`
	Cash   string `json:"cash_paid_in_period"`
}

type EarningsTrend struct {
	reportRange
	Interval string           `json:"interval"`
	Items    []EarningsBucket `json:"items"`
}
