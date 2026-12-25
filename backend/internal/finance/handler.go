package finance

import (
	"encoding/json"
	"errors"
	"net/http"
	"strconv"
	"strings"

	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/auth"
	appErrors "github.com/vamshi1188/Sadgurucatering_os/backend/internal/errors"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/response"
)

type Handler struct {
	service *Service
}

func NewHandler(service *Service) *Handler {
	return &Handler{service: service}
}

type entryRequest struct {
	Description string  `json:"description"`
	Amount      string  `json:"amount"`
	RequestID   *string `json:"request_id"`
}

func eventIDFromPath(path string, suffix string) (int64, bool) {
	const prefix = "/api/v1/events/"

	value := strings.TrimPrefix(path, prefix)
	value = strings.TrimSuffix(value, suffix)

	if value == "" || strings.Contains(value, "/") {
		return 0, false
	}

	id, err := strconv.ParseInt(value, 10, 64)
	return id, err == nil && id > 0
}

func expenseIDsFromPath(path string) (int64, int64, bool) {
	const prefix = "/api/v1/events/"
	value := strings.TrimPrefix(path, prefix)
	parts := strings.Split(value, "/")
	if len(parts) != 3 || parts[0] == "" || parts[1] != "expenses" || parts[2] == "" {
		return 0, 0, false
	}

	eventID, eventErr := strconv.ParseInt(parts[0], 10, 64)
	entryID, entryErr := strconv.ParseInt(parts[2], 10, 64)
	return eventID, entryID, eventErr == nil && entryErr == nil && eventID > 0 && entryID > 0
}

func incomeIDsFromPath(path string) (int64, int64, bool) {
	const prefix = "/api/v1/events/"
	value := strings.TrimPrefix(path, prefix)
	parts := strings.Split(value, "/")
	if len(parts) != 3 || parts[0] == "" || parts[1] != "income" || parts[2] == "" {
		return 0, 0, false
	}

	eventID, eventErr := strconv.ParseInt(parts[0], 10, 64)
	entryID, entryErr := strconv.ParseInt(parts[2], 10, 64)
	return eventID, entryID, eventErr == nil && entryErr == nil && eventID > 0 && entryID > 0
}

func decodeEntryRequest(w http.ResponseWriter, r *http.Request) (entryRequest, bool) {
	r.Body = http.MaxBytesReader(w, r.Body, 4096)

	var req entryRequest

	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		response.WriteError(
			w,
			appErrors.InvalidRequest("Invalid request body"),
		)
		return entryRequest{}, false
	}

	return req, true
}

func (h *Handler) AddIncome(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		response.WriteError(w, appErrors.NotFoundError("Resource not found"))
		return
	}

	eventID, ok := eventIDFromPath(r.URL.Path, "/income")
	if !ok {
		response.WriteError(w, appErrors.NotFoundError("Event not found"))
		return
	}

	req, ok := decodeEntryRequest(w, r)
	if !ok {
		return
	}

	var entry Entry
	var err error
	if req.RequestID == nil {
		entry, err = h.service.AddIncome(r.Context(), eventID, req.Description, req.Amount)
	} else {
		actor, role := auth.CurrentUserIdentity(r)
		if actor <= 0 || role != "owner" {
			response.WriteError(w, appErrors.ForbiddenError("Owner permission required"))
			return
		}
		entry, err = h.service.AddIncomeOnce(r.Context(), actor, eventID, req.Description, req.Amount, *req.RequestID)
	}
	if errors.Is(err, ErrIncomeRequestConflict) {
		response.WriteError(w, appErrors.ConflictError("Income request already used. Refresh recorded income before continuing."))
		return
	}
	if err == ErrNotFound {
		response.WriteError(w, appErrors.NotFoundError("Event not found"))
		return
	}
	if err != nil {
		if errors.Is(err, ErrInvalidAmount) || errors.Is(err, ErrInvalidInput) {
			response.WriteError(w, appErrors.InvalidRequest(err.Error()))
		} else {
			response.WriteError(w, appErrors.InternalError("Unable to record entry"))
		}
		return
	}

	response.Write(w, http.StatusCreated, entry, "")
}

func (h *Handler) AddExpense(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		response.WriteError(w, appErrors.NotFoundError("Resource not found"))
		return
	}

	eventID, ok := eventIDFromPath(r.URL.Path, "/expenses")
	if !ok {
		response.WriteError(w, appErrors.NotFoundError("Event not found"))
		return
	}

	req, ok := decodeEntryRequest(w, r)
	if !ok {
		return
	}

	entry, err := h.service.AddExpense(
		r.Context(),
		eventID,
		req.Description,
		req.Amount,
	)
	if err == ErrNotFound {
		response.WriteError(w, appErrors.NotFoundError("Event not found"))
		return
	}
	if err != nil {
		if errors.Is(err, ErrInvalidAmount) || errors.Is(err, ErrInvalidInput) {
			response.WriteError(w, appErrors.InvalidRequest(err.Error()))
		} else {
			response.WriteError(w, appErrors.InternalError("Unable to record entry"))
		}
		return
	}

	response.Write(w, http.StatusCreated, entry, "")
}

func (h *Handler) DeleteExpense(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodDelete {
		response.WriteError(w, appErrors.NotFoundError("Resource not found"))
		return
	}

	eventID, entryID, ok := expenseIDsFromPath(r.URL.Path)
	if !ok {
		response.WriteError(w, appErrors.NotFoundError("Expense not found"))
		return
	}

	err := h.service.DeleteExpense(r.Context(), eventID, entryID)
	if err == ErrEntryNotFound {
		response.WriteError(w, appErrors.NotFoundError("Expense not found"))
		return
	}
	if appErrors.IsReferenced(err) {
		response.WriteError(w, appErrors.ConflictError("Expense has linked financial history"))
		return
	}
	if err != nil {
		response.WriteError(w, appErrors.InternalError("Unable to delete expense"))
		return
	}

	w.WriteHeader(http.StatusNoContent)
}

func (h *Handler) DeleteIncome(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodDelete {
		response.WriteError(w, appErrors.NotFoundError("Resource not found"))
		return
	}

	eventID, entryID, ok := incomeIDsFromPath(r.URL.Path)
	if !ok {
		response.WriteError(w, appErrors.NotFoundError("Income not found"))
		return
	}

	err := h.service.DeleteIncome(r.Context(), eventID, entryID)
	if err == ErrEntryNotFound {
		response.WriteError(w, appErrors.NotFoundError("Income not found"))
		return
	}
	if err != nil {
		response.WriteError(w, appErrors.InternalError("Unable to delete income"))
		return
	}

	w.WriteHeader(http.StatusNoContent)
}

func (h *Handler) GetFinancials(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		response.WriteError(w, appErrors.NotFoundError("Resource not found"))
		return
	}

	eventID, ok := eventIDFromPath(r.URL.Path, "/financials")
	if !ok {
		response.WriteError(w, appErrors.NotFoundError("Event not found"))
		return
	}

	financials, err := h.service.GetFinancials(r.Context(), eventID)
	if err == ErrNotFound {
		response.WriteError(w, appErrors.NotFoundError("Event not found"))
		return
	}
	if err != nil {
		response.WriteError(
			w,
			appErrors.InternalError("Unable to retrieve event financials"),
		)
		return
	}

	response.Write(w, http.StatusOK, financials, "")
}
