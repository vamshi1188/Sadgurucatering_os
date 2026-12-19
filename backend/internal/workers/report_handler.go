package workers

import (
	"net/http"
	"net/url"
)

// Called inside the existing authenticated, role-checked workers dispatcher.
func (h *Handler) handleReport(w http.ResponseWriter, r *http.Request, parts []string) bool {
	var id int64
	switch len(parts) {
	case 2:
		switch parts[1] {
		case "summary", "rankings", "directory", "outstanding", "events", "earnings":
		default:
			return false
		}
	case 3:
		var ok bool
		id, ok = parseWorkerID(parts[1])
		if !ok {
			return false
		}
		switch parts[2] {
		case "summary", "events", "payments", "earnings":
		default:
			return false
		}
	default:
		return false
	}
	if r.Method != http.MethodGet {
		writeWorkerMethodNotAllowed(w, "GET")
		return true
	}
	values, err := url.ParseQuery(r.URL.RawQuery)
	if err != nil {
		writeWorkerError(w, ErrInvalidInput)
		return true
	}
	data, err := h.service.report(r.Context(), parts[len(parts)-1], id, values)
	writeWorkerResult(w, http.StatusOK, data, err)
	return true
}
