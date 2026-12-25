package workers

import (
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"strconv"
	"strings"

	appErrors "github.com/vamshi1188/Sadgurucatering_os/backend/internal/errors"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/response"
)

const maxWorkerRequestSize = 16 * 1024

// CurrentUserFunc retrieves the authenticated user's
// ID and role from the request context.
type CurrentUserFunc func(*http.Request) (int64, string)

// Handler handles worker-related HTTP requests.
type Handler struct {
	service     *Service
	currentUser CurrentUserFunc
}

// NewHandler creates a worker HTTP handler.
func NewHandler(
	service *Service,
	currentUser CurrentUserFunc,
) *Handler {
	return &Handler{
		service:     service,
		currentUser: currentUser,
	}
}

// IsWorkerPath identifies routes belonging to this module.
func IsWorkerPath(path string) bool {
	if !strings.HasPrefix(path, "/api/v1/") {
		return false
	}

	parts := strings.Split(
		strings.TrimPrefix(path, "/api/v1/"),
		"/",
	)

	if parts[0] == "serving" || parts[0] == "workers" ||
		parts[0] == "event-workers" {
		return true
	}

	return len(parts) >= 3 &&
		parts[0] == "events" &&
		(parts[2] == "workers" || parts[2] == "serving")
}

// ServeHTTP dispatches authenticated worker requests.
func (h *Handler) ServeHTTP(
	w http.ResponseWriter,
	r *http.Request,
) {
	if !IsWorkerPath(r.URL.Path) {
		writeWorkerNotFound(w)
		return
	}

	// Fail closed if authentication is unavailable.
	if h.currentUser == nil {
		response.WriteError(
			w,
			appErrors.UnauthorizedError(
				"Authentication required",
			),
		)
		return
	}

	userID, role := h.currentUser(r)

	if userID <= 0 {
		response.WriteError(
			w,
			appErrors.UnauthorizedError(
				"Authentication required",
			),
		)
		return
	}

	if role != "owner" && role != "supervisor" {
		response.WriteError(
			w,
			appErrors.ForbiddenError(
				"Access denied",
			),
		)
		return
	}

	// Only owners can modify worker records.
	if r.Method != http.MethodGet && role != "owner" {
		response.WriteError(
			w,
			appErrors.ForbiddenError(
				"Owner role required",
			),
		)
		return
	}

	parts := strings.Split(
		strings.TrimPrefix(r.URL.Path, "/api/v1/"),
		"/",
	)

	if parts[0] == "serving" || (parts[0] == "events" && parts[2] == "serving") {
		h.handleServing(w, r, parts, userID, role == "owner")
		return
	}
	switch parts[0] {
	case "workers":
		h.handleWorkers(w, r, parts)

	case "events":
		h.handleEventWorkers(w, r, parts)

	case "event-workers":
		h.handleAssignments(w, r, parts, userID, role == "owner")

	default:
		writeWorkerNotFound(w)
	}
}

// parseWorkerID validates positive numeric identifiers.
func parseWorkerID(value string) (int64, bool) {
	if value == "" ||
		strings.Trim(value, "0123456789") != "" {
		return 0, false
	}

	id, err := strconv.ParseInt(value, 10, 64)

	return id, err == nil && id > 0
}

// decodeWorkerJSON validates and decodes a JSON object.
func decodeWorkerJSON[T any](
	w http.ResponseWriter,
	r *http.Request,
) (T, bool) {
	var zero T
	var input *T

	r.Body = http.MaxBytesReader(
		w,
		r.Body,
		maxWorkerRequestSize,
	)

	decoder := json.NewDecoder(r.Body)
	decoder.DisallowUnknownFields()

	if err := decoder.Decode(&input); err != nil ||
		input == nil {
		response.WriteError(
			w,
			appErrors.InvalidRequest(
				"Invalid request body",
			),
		)
		return zero, false
	}

	// Reject additional JSON objects or trailing data.
	var extra any

	if err := decoder.Decode(&extra); err != io.EOF {
		response.WriteError(
			w,
			appErrors.InvalidRequest(
				"Request must contain one JSON object",
			),
		)
		return zero, false
	}

	return *input, true
}

// writeWorkerNotFound returns a standard API 404 response.
func writeWorkerNotFound(w http.ResponseWriter) {
	response.WriteError(
		w,
		appErrors.NotFoundError(
			"Resource not found",
		),
	)
}

// writeWorkerMethodNotAllowed returns HTTP 405.
func writeWorkerMethodNotAllowed(
	w http.ResponseWriter,
	allowed string,
) {
	w.Header().Set("Allow", allowed)

	response.WriteError(
		w,
		appErrors.New(
			"METHOD_NOT_ALLOWED",
			"Method not allowed",
			http.StatusMethodNotAllowed,
		),
	)
}

// writeWorkerError maps business errors to HTTP responses.
//
// Unexpected database errors are never exposed to clients.
func writeWorkerError(
	w http.ResponseWriter,
	err error,
) {
	switch {
	case errors.Is(err, ErrWorkerNotFound):
		response.WriteError(
			w,
			appErrors.NotFoundError("Worker not found"),
		)

	case errors.Is(err, ErrEventNotFound):
		response.WriteError(
			w,
			appErrors.NotFoundError("Event not found"),
		)

	case errors.Is(err, ErrAssignmentNotFound):
		response.WriteError(
			w,
			appErrors.NotFoundError(
				"Worker assignment not found",
			),
		)

	case errors.Is(err, ErrInvalidInput),
		errors.Is(err, ErrInvalidAmount):

		response.WriteError(
			w,
			appErrors.InvalidRequest(err.Error()),
		)

	case errors.Is(err, errGroupChanged), errors.Is(err, ErrAssignmentLocked), errors.Is(err, ErrDuplicateAssignment),
		errors.Is(err, ErrInactiveWorker),
		errors.Is(err, ErrWageNotConfirmed),
		errors.Is(err, ErrOverpayment),
		errors.Is(err, ErrPaymentConflict),
		errors.Is(err, ErrWageBelowPaid):

		response.WriteError(
			w,
			appErrors.ConflictError(err.Error()),
		)

	default:
		response.WriteError(
			w,
			appErrors.InternalError(
				"Unable to complete worker operation",
			),
		)
	}
}

// writeWorkerResult returns a successful result
// or maps the operation's error.
func writeWorkerResult(
	w http.ResponseWriter,
	status int,
	data any,
	err error,
) {
	if err != nil {
		writeWorkerError(w, err)
		return
	}

	response.Write(w, status, data, "")
}

// handleWorkers dispatches worker profile requests.
func (h *Handler) handleWorkers(
	w http.ResponseWriter,
	r *http.Request,
	parts []string,
) {
	if h.handleReport(w, r, parts) {
		return
	}
	if len(parts) == 1 {
		switch r.Method {
		case http.MethodGet:
			h.ListWorkers(w, r)

		case http.MethodPost:
			h.CreateWorker(w, r)

		default:
			writeWorkerMethodNotAllowed(w, "GET, POST")
		}

		return
	}

	id, ok := parseWorkerID(parts[1])
	if !ok {
		writeWorkerNotFound(w)
		return
	}

	if len(parts) == 2 {
		switch r.Method {
		case http.MethodGet:
			worker, err := h.service.GetWorkerByID(
				r.Context(),
				id,
			)

			writeWorkerResult(
				w, http.StatusOK, worker, err,
			)

		case http.MethodPut:
			h.UpdateWorker(w, r, id)

		default:
			writeWorkerMethodNotAllowed(w, "GET, PUT")
		}

		return
	}

	if len(parts) == 3 && parts[2] == "active" {
		if r.Method != http.MethodPatch {
			writeWorkerMethodNotAllowed(w, "PATCH")
			return
		}

		h.SetWorkerActive(w, r, id)
		return
	}

	writeWorkerNotFound(w)
}

// CreateWorker registers a worker.
func (h *Handler) CreateWorker(
	w http.ResponseWriter,
	r *http.Request,
) {
	input, ok := decodeWorkerJSON[CreateWorkerInput](w, r)
	if !ok {
		return
	}

	worker, err := h.service.CreateWorker(
		r.Context(),
		input,
	)

	writeWorkerResult(
		w,
		http.StatusCreated,
		worker,
		err,
	)
}

// ListWorkers retrieves searchable worker profiles.
func (h *Handler) ListWorkers(
	w http.ResponseWriter,
	r *http.Request,
) {
	query := r.URL.Query()

	search := query.Get("search")
	activeOnly := false

	switch query.Get("active_only") {
	case "", "false":
		activeOnly = false

	case "true":
		activeOnly = true

	default:
		response.WriteError(
			w,
			appErrors.InvalidRequest(
				"active_only must be true or false",
			),
		)
		return
	}

	workers, err := h.service.ListWorkers(
		r.Context(),
		search,
		activeOnly,
	)

	writeWorkerResult(
		w,
		http.StatusOK,
		workers,
		err,
	)
}

// updateWorkerRequest requires an explicit active value.
type updateWorkerRequest struct {
	Name        string  `json:"name"`
	Phone       *string `json:"phone"`
	DefaultRole *string `json:"default_role"`
	Address     *string `json:"address"`
	Active      *bool   `json:"active"`
}

// UpdateWorker replaces a worker profile.
func (h *Handler) UpdateWorker(
	w http.ResponseWriter,
	r *http.Request,
	id int64,
) {
	input, ok := decodeWorkerJSON[updateWorkerRequest](w, r)
	if !ok {
		return
	}

	if input.Active == nil {
		response.WriteError(
			w,
			appErrors.InvalidRequest(
				"active is required",
			),
		)
		return
	}

	worker, err := h.service.UpdateWorker(
		r.Context(),
		id,
		UpdateWorkerInput{
			Name:        input.Name,
			Phone:       input.Phone,
			DefaultRole: input.DefaultRole, Address: input.Address,
			Active: *input.Active,
		},
	)

	writeWorkerResult(
		w,
		http.StatusOK,
		worker,
		err,
	)
}

// SetWorkerActive activates or deactivates a worker.
func (h *Handler) SetWorkerActive(
	w http.ResponseWriter,
	r *http.Request,
	id int64,
) {
	type request struct {
		Active *bool `json:"active"`
	}

	input, ok := decodeWorkerJSON[request](w, r)
	if !ok {
		return
	}

	if input.Active == nil {
		response.WriteError(
			w,
			appErrors.InvalidRequest(
				"active is required",
			),
		)
		return
	}

	worker, err := h.service.SetWorkerActive(
		r.Context(),
		id,
		*input.Active,
	)

	writeWorkerResult(
		w,
		http.StatusOK,
		worker,
		err,
	)
}

// handleEventWorkers dispatches event-level requests.
func (h *Handler) handleEventWorkers(
	w http.ResponseWriter,
	r *http.Request,
	parts []string,
) {
	if len(parts) != 3 || parts[2] != "workers" {
		writeWorkerNotFound(w)
		return
	}

	eventID, ok := parseWorkerID(parts[1])
	if !ok {
		writeWorkerNotFound(w)
		return
	}

	switch r.Method {
	case http.MethodGet:
		summary, err := h.service.GetEventWorkerSummary(
			r.Context(),
			eventID,
		)

		writeWorkerResult(
			w,
			http.StatusOK,
			summary,
			err,
		)

	case http.MethodPost:
		h.AssignWorker(w, r, eventID)

	default:
		writeWorkerMethodNotAllowed(w, "GET, POST")
	}
}

// AssignWorker assigns a worker to an event.
func (h *Handler) AssignWorker(
	w http.ResponseWriter,
	r *http.Request,
	eventID int64,
) {
	input, ok := decodeWorkerJSON[AssignWorkerInput](w, r)
	if !ok {
		return
	}

	worker, err := h.service.AssignWorker(
		r.Context(),
		eventID,
		input,
	)

	writeWorkerResult(
		w,
		http.StatusCreated,
		worker,
		err,
	)
}

// handleAssignments dispatches individual assignment
// and payment requests.
func (h *Handler) handleAssignments(
	w http.ResponseWriter,
	r *http.Request,
	parts []string,
	userID int64, owner bool,
) {
	if len(parts) < 2 {
		writeWorkerNotFound(w)
		return
	}

	assignmentID, ok := parseWorkerID(parts[1])
	if !ok {
		writeWorkerNotFound(w)
		return
	}

	if len(parts) == 2 {
		switch r.Method {
		case http.MethodGet:
			worker, err := h.service.GetEventWorkerByID(
				r.Context(),
				assignmentID,
			)

			writeWorkerResult(
				w, http.StatusOK, worker, err,
			)

		case http.MethodPut:
			h.UpdateEventWorker(w, r, assignmentID)
		case http.MethodDelete:
			err := h.service.RemoveAssignment(r.Context(), assignmentID)
			writeWorkerResult(w, http.StatusOK, map[string]int64{"id": assignmentID}, err)
		default:
			writeWorkerMethodNotAllowed(w, "GET, PUT, DELETE")
		}

		return
	}

	if len(parts) == 3 && parts[2] == "payments" {
		switch r.Method {
		case http.MethodGet:
			payments, err := h.service.ListWorkerPayments(
				r.Context(),
				assignmentID,
			)

			if !owner {
				for i := range payments {
					payments[i].Payer = nil
				}
			}
			writeWorkerResult(
				w, http.StatusOK, payments, err,
			)

		case http.MethodPost:
			h.RecordPayment(
				w,
				r,
				assignmentID,
				userID,
			)

		default:
			writeWorkerMethodNotAllowed(w, "GET, POST")
		}

		return
	}

	writeWorkerNotFound(w)
}

// updateEventWorkerRequest requires earned_wage to
// be explicitly supplied as a decimal string or null.
type updateEventWorkerRequest struct {
	WorkRole   string          `json:"work_role"`
	AgreedWage string          `json:"agreed_wage"`
	EarnedWage json.RawMessage `json:"earned_wage"`
	Notes      *string         `json:"notes"`
}

// UpdateEventWorker updates and confirms worker wages.
func (h *Handler) UpdateEventWorker(
	w http.ResponseWriter,
	r *http.Request,
	assignmentID int64,
) {
	input, ok := decodeWorkerJSON[updateEventWorkerRequest](w, r)
	if !ok {
		return
	}

	if len(input.EarnedWage) == 0 {
		response.WriteError(
			w,
			appErrors.InvalidRequest(
				"earned_wage is required; use null if unconfirmed",
			),
		)
		return
	}

	var earnedWage *string

	if err := json.Unmarshal(
		input.EarnedWage,
		&earnedWage,
	); err != nil {
		response.WriteError(
			w,
			appErrors.InvalidRequest(
				"earned_wage must be a decimal string or null",
			),
		)
		return
	}

	worker, err := h.service.UpdateEventWorker(
		r.Context(),
		assignmentID,
		UpdateEventWorkerInput{
			WorkRole:   input.WorkRole,
			AgreedWage: input.AgreedWage,
			EarnedWage: earnedWage,
			Notes:      input.Notes,
		},
	)

	writeWorkerResult(
		w,
		http.StatusOK,
		worker,
		err,
	)
}

// RecordPayment records a wage payment using the
// authenticated user's ID, never a client-supplied ID.
func (h *Handler) RecordPayment(
	w http.ResponseWriter,
	r *http.Request,
	assignmentID int64,
	userID int64,
) {
	input, ok := decodeWorkerJSON[RecordPaymentInput](w, r)
	if !ok {
		return
	}

	payment, err := h.service.RecordPayment(
		r.Context(),
		assignmentID,
		input,
		userID,
	)

	writeWorkerResult(
		w,
		http.StatusCreated,
		payment,
		err,
	)
}
