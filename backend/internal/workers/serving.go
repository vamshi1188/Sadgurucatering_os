package workers

import (
	"context"
	"errors"
	"net/http"
	"net/url"
	"strconv"
	"strings"
)

var errGroupChanged = errors.New("serving group already exists, changed or confirmed")

type servingRepository interface {
	servingEvent(context.Context, int64) (servingEvent, error)
	saveServing(context.Context, int64, int64, servingInput) (servingGroup, error)
	confirmServing(context.Context, int64, int64, int64) (servingGroup, error)
	payServing(context.Context, int64, RecordPaymentInput, int64) (WorkerPayment, error)
	servingPayments(context.Context, int64, reportQuery, *string, bool) (ReportPage[PaymentHistory], error)
}

type servingGroup struct {
	ID        int64   `json:"id"`
	EventID   int64   `json:"event_id"`
	Version   int64   `json:"version"`
	Headcount int     `json:"headcount"`
	Rate      string  `json:"wage_per_person"`
	Cost      string  `json:"wage_cost"`
	Confirmed bool    `json:"confirmed"`
	Paid      string  `json:"paid_amount"`
	Pending   *string `json:"pending_amount"`
}
type servingEvent struct {
	Group *servingGroup `json:"group"`
}
type servingInput struct {
	Headcount int    `json:"headcount"`
	Rate      string `json:"wage_per_person"`
	Version   int64  `json:"version"`
}

func (in *servingInput) validate(create bool) error {
	if in.Headcount < 1 || in.Headcount > 100000 || (create && in.Version != 0) || (!create && in.Version <= 0) {
		return ErrInvalidInput
	}
	normalized, err := validateMoney(in.Rate, "wage_per_person", false)
	if err != nil {
		return err
	}
	paise, err := strconv.ParseInt(strings.ReplaceAll(normalized, ".", ""), 10, 64)
	if err != nil || paise*int64(in.Headcount) > 999999999999 {
		return ErrInvalidAmount
	}
	in.Rate = normalized
	return nil
}

// Called after role checks by the worker dispatcher. Creation uses an event
// identifier. Every later mutation references the stable group identifier.
func (h *Handler) handleServing(w http.ResponseWriter, r *http.Request, parts []string, actor int64, owner bool) {
	if len(parts) < 2 || len(parts) > 3 {
		writeWorkerNotFound(w)
		return
	}
	ctx := r.Context()
	repo := h.service.repository
	values, err := url.ParseQuery(r.URL.RawQuery)
	if err != nil || r.Method != http.MethodGet && len(values) != 0 {
		writeWorkerError(w, ErrInvalidInput)
		return
	}
	if len(parts) == 2 && (parts[1] == "report" || parts[1] == "payments") {
		if r.Method != http.MethodGet {
			writeWorkerMethodNotAllowed(w, "GET")
			return
		}
		if parts[1] == "payments" {
			h.servingHistory(w, r, 0, values, owner)
			return
		}
		result, err := h.service.report(ctx, "serving", 0, values)
		writeWorkerResult(w, http.StatusOK, result, err)
		return
	}
	id, ok := parseWorkerID(parts[1])
	if !ok {
		writeWorkerNotFound(w)
		return
	}
	create := parts[0] == "events"
	if create || len(parts) == 2 {
		if create && r.Method == http.MethodGet {
			if len(values) != 0 {
				writeWorkerError(w, ErrInvalidInput)
				return
			}
			result, err := repo.servingEvent(ctx, id)
			writeWorkerResult(w, http.StatusOK, result, err)
			return
		}
		if create && r.Method != http.MethodPost {
			writeWorkerMethodNotAllowed(w, "GET, POST")
			return
		}
		if !create && r.Method != http.MethodPut {
			writeWorkerMethodNotAllowed(w, "PUT")
			return
		}
		input, ok := decodeWorkerJSON[servingInput](w, r)
		if !ok {
			return
		}
		if err := input.validate(create); err != nil {
			writeWorkerError(w, err)
			return
		}
		result, err := repo.saveServing(ctx, id, actor, input)
		status := http.StatusOK
		if create {
			status = http.StatusCreated
		}
		writeWorkerResult(w, status, result, err)
		return
	}
	switch parts[2] {
	case "confirm":
		if r.Method != http.MethodPost {
			writeWorkerMethodNotAllowed(w, "POST")
			return
		}
		input, ok := decodeWorkerJSON[struct {
			Version int64 `json:"version"`
		}](w, r)
		if !ok {
			return
		}
		if input.Version <= 0 {
			writeWorkerError(w, ErrInvalidInput)
			return
		}
		result, err := repo.confirmServing(ctx, id, actor, input.Version)
		writeWorkerResult(w, http.StatusOK, result, err)
	case "payments":
		switch r.Method {
		case http.MethodPost:
			input, ok := decodeWorkerJSON[RecordPaymentInput](w, r)
			if !ok {
				return
			}
			result, err := h.service.pay(ctx, id, input, actor, true)
			writeWorkerResult(w, http.StatusCreated, result, err)
		case http.MethodGet:
			h.servingHistory(w, r, id, values, owner)
		default:
			writeWorkerMethodNotAllowed(w, "GET, POST")
		}
	default:
		writeWorkerNotFound(w)
	}
}

func (h *Handler) servingHistory(w http.ResponseWriter, r *http.Request, id int64, values url.Values, owner bool) {
	var requestID *string
	if values.Has("request_id") {
		uuid, err := validateRequestID(values.Get("request_id"))
		if err != nil || len(values) != 1 || len(values["request_id"]) != 1 || id == 0 {
			writeWorkerError(w, ErrInvalidInput)
			return
		}
		requestID = &uuid
		values.Del("request_id")
	}
	if id != 0 {
		if values.Has("period") {
			writeWorkerError(w, ErrInvalidInput)
			return
		}
		values.Set("period", "all_time")
	}
	q, err := reportOptions("payments", 0, h.service.now(), values)
	if err != nil {
		writeWorkerError(w, err)
		return
	}
	page, err := h.service.repository.servingPayments(r.Context(), id, q, requestID, owner)
	writeWorkerResult(w, http.StatusOK, page, err)
}
