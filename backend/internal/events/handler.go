package events

import (
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"strconv"
	"strings"
	"time"

	appErrors "github.com/vamshi1188/Sadgurucatering_os/backend/internal/errors"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/response"
)

type Handler struct {
	service *Service
}

func NewHandler(service *Service) *Handler {
	return &Handler{service: service}
}

type createEventRequest struct {
	Title      string `json:"title"`
	EventDate  string `json:"event_date"`
	Venue      string `json:"venue"`
	GuestCount int    `json:"guest_count"`
	Status     Status `json:"status"`
}

func (h *Handler) Create(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		response.WriteError(
			w,
			appErrors.NotFoundError("Resource not found"),
		)
		return
	}

	r.Body = http.MaxBytesReader(w, r.Body, 16*1024)

	var req createEventRequest

	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		response.WriteError(
			w,
			appErrors.InvalidRequest("Invalid request body"),
		)
		return
	}

	event, err := h.service.Create(
		r.Context(),
		CreateInput{
			Title:      req.Title,
			EventDate:  req.EventDate,
			Venue:      req.Venue,
			GuestCount: req.GuestCount,
			Status:     req.Status,
		},
	)
	if err != nil {
		writeMutationError(w, err)
		return
	}

	response.Write(
		w,
		http.StatusCreated,
		event,
		"",
	)
}

func (h *Handler) List(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		response.WriteError(
			w,
			appErrors.NotFoundError("Resource not found"),
		)
		return
	}

	events, err := h.service.List(r.Context())
	if err != nil {
		response.WriteError(
			w,
			appErrors.InternalError("Unable to list events"),
		)
		return
	}

	response.Write(
		w,
		http.StatusOK,
		events,
		"",
	)
}

func (h *Handler) GetByID(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		response.WriteError(
			w,
			appErrors.NotFoundError("Resource not found"),
		)
		return
	}

	const prefix = "/api/v1/events/"

	idText := strings.TrimPrefix(r.URL.Path, prefix)

	if idText == "" || strings.Contains(idText, "/") {
		response.WriteError(
			w,
			appErrors.NotFoundError("Resource not found"),
		)
		return
	}

	id, err := strconv.ParseInt(idText, 10, 64)
	if err != nil || id <= 0 {
		response.WriteError(
			w,
			appErrors.NotFoundError("Event not found"),
		)
		return
	}

	event, err := h.service.GetByID(r.Context(), id)
	if err == ErrNotFound {
		response.WriteError(
			w,
			appErrors.NotFoundError("Event not found"),
		)
		return
	}

	if err != nil {
		response.WriteError(
			w,
			appErrors.InternalError("Unable to retrieve event"),
		)
		return
	}

	response.Write(
		w,
		http.StatusOK,
		event,
		"",
	)
}

func (h *Handler) Delete(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodDelete {
		response.WriteError(w, appErrors.NotFoundError("Resource not found"))
		return
	}

	const prefix = "/api/v1/events/"
	idText := strings.TrimPrefix(r.URL.Path, prefix)
	if idText == "" || strings.Contains(idText, "/") {
		response.WriteError(w, appErrors.NotFoundError("Resource not found"))
		return
	}

	id, err := strconv.ParseInt(idText, 10, 64)
	if err != nil || id <= 0 {
		response.WriteError(w, appErrors.NotFoundError("Event not found"))
		return
	}

	if err := h.service.Delete(r.Context(), id); err == ErrNotFound {
		response.WriteError(w, appErrors.NotFoundError("Event not found"))
		return
	} else if appErrors.IsReferenced(err) {
		response.WriteError(w, appErrors.ConflictError("This event cannot be deleted because it contains financial records or worker history."))
		return
	} else if err != nil {
		response.WriteError(w, appErrors.InternalError("Unable to delete event"))
		return
	}

	w.WriteHeader(http.StatusNoContent)
}

type updateEventStatusRequest struct {
	Status Status `json:"status"`
}

func (h *Handler) UpdateStatus(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPatch {
		response.WriteError(
			w,
			appErrors.NotFoundError("Resource not found"),
		)
		return
	}

	const prefix = "/api/v1/events/"

	idText := strings.TrimPrefix(r.URL.Path, prefix)
	idText = strings.TrimSuffix(idText, "/status")

	if idText == "" || strings.Contains(idText, "/") {
		response.WriteError(
			w,
			appErrors.NotFoundError("Resource not found"),
		)
		return
	}

	id, err := strconv.ParseInt(idText, 10, 64)
	if err != nil || id <= 0 {
		response.WriteError(
			w,
			appErrors.NotFoundError("Event not found"),
		)
		return
	}

	r.Body = http.MaxBytesReader(w, r.Body, 4096)

	var req updateEventStatusRequest

	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		response.WriteError(
			w,
			appErrors.InvalidRequest("Invalid request body"),
		)
		return
	}

	event, err := h.service.UpdateStatus(
		r.Context(),
		id,
		req.Status,
	)

	if err != nil {
		writeMutationError(w, err)
		return
	}
	response.Write(w, http.StatusOK, event, "")
}

func writeMutationError(w http.ResponseWriter, err error) {
	var invalid validationError
	switch {
	case errors.Is(err, ErrNotFound):
		response.WriteError(w, appErrors.NotFoundError("Event not found"))
	case errors.Is(err, ErrConflict):
		response.WriteError(w, appErrors.ConflictError("Event changed or transition not allowed. Refresh and try again."))
	case errors.As(err, &invalid):
		response.WriteError(w, appErrors.InvalidRequest(invalid.Error()))
	default:
		response.WriteError(w, appErrors.InternalError("Unable to save event"))
	}
}

// Decode each field once. Decoding JSON null into a pointer alone would
// otherwise make it indistinguishable from an omitted property.
func decodeUpdate(body io.Reader) (UpdateInput, error) {
	var req UpdateInput
	fields := map[string]any{
		"title": &req.Title, "event_date": &req.EventDate, "venue": &req.Venue, "guest_count": &req.GuestCount,
	}
	invalid := validationError("Expected an event details object with non-null fields")
	dec := json.NewDecoder(body)
	if tok, err := dec.Token(); err != nil || tok != json.Delim('{') {
		return req, invalid
	}
	for dec.More() {
		name, err := dec.Token()
		key, ok := name.(string)
		if err != nil || !ok || fields[key] == nil {
			return req, validationError("Unknown or duplicate event field")
		}
		var raw json.RawMessage
		if dec.Decode(&raw) != nil || string(raw) == "null" || json.Unmarshal(raw, fields[key]) != nil {
			return req, invalid
		}
		delete(fields, key)
	}
	if tok, err := dec.Token(); err != nil || tok != json.Delim('}') || dec.Decode(new(any)) != io.EOF {
		return req, invalid
	}
	return req, nil
}

func (h *Handler) Update(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPatch {
		response.WriteError(w, appErrors.NotFoundError("Resource not found"))
		return
	}
	raw := strings.TrimPrefix(r.URL.Path, "/api/v1/events/")
	id, err := strconv.ParseInt(raw, 10, 64)
	if err != nil || id <= 0 || strings.HasPrefix(raw, "+") {
		response.WriteError(w, appErrors.InvalidRequest("Invalid event ID"))
		return
	}
	req, err := decodeUpdate(http.MaxBytesReader(w, r.Body, 16*1024))
	if err != nil {
		writeMutationError(w, err)
		return
	}
	if tag := r.Header.Get("If-Match"); tag != "" {
		value, err := strconv.Unquote(tag)
		expected, parseErr := time.Parse(time.RFC3339Nano, value)
		if err != nil || parseErr != nil || tag[0] != '"' {
			response.WriteError(w, appErrors.InvalidRequest("If-Match requires the quoted updated_at timestamp"))
			return
		}
		req.Expected = &expected
	}
	event, err := h.service.Update(r.Context(), id, req)
	if err != nil {
		writeMutationError(w, err)
		return
	}
	response.Write(w, http.StatusOK, event, "")
}
