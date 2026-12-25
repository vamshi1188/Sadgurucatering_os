package dashboard

import (
	"encoding/json"
	"net/http"
	"net/url"
	"slices"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"

	appErrors "github.com/vamshi1188/Sadgurucatering_os/backend/internal/errors"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/response"
)

func validQuery(r *http.Request, names ...string) bool {
	q, err := url.ParseQuery(r.URL.RawQuery)
	if err != nil {
		return false
	}
	for key, values := range q {
		if len(values) != 1 || !slices.Contains(names, key) || values[0] == "" {
			return false
		}
	}
	return true
}

func badFilter(w http.ResponseWriter) {
	response.WriteError(w, appErrors.InvalidRequest(invalidFilter.Error()))
}

// Each statement builds a single bounded document in one MVCC snapshot.
// Monetary amounts are cast to text in PostgreSQL before JSON encoding.
func (h *Handler) read(w http.ResponseWriter, r *http.Request, query string, args ...any) {
	var document json.RawMessage
	err := h.service.repository.db.QueryRowContext(r.Context(), query, args...).Scan(&document)
	if err != nil {
		response.WriteError(w, appErrors.InternalError("Unable to retrieve dashboard data"))
		return
	}
	response.Write(w, http.StatusOK, document, r.Header.Get("X-Request-ID"))
}

func (h *Handler) Analytics(w http.ResponseWriter, r *http.Request) {
	if !validQuery(r, "period", "from", "to", "basis", "compare") {
		badFilter(w)
		return
	}
	q := r.URL.Query()
	now := time.Now()
	p, err := resolve(q, now)
	if err != nil {
		badFilter(w)
		return
	}
	source := eventCosts
	switch q.Get("basis") {
	case "", "event":
	case "transaction":
		source = transactions
	default:
		badFilter(w)
		return
	}
	a, b := p.current.bounds()
	c, d := p.previous.bounds()
	h.read(w, r, source+analyticsSQL, a, b, c, d, businessDate(now).Format(time.DateOnly))
}

func (h *Handler) Workforce(w http.ResponseWriter, r *http.Request) {
	if !validQuery(r, "period", "from", "to") {
		badFilter(w)
		return
	}
	now := time.Now()
	p, err := resolve(r.URL.Query(), now)
	if err != nil {
		badFilter(w)
		return
	}
	a, b := p.current.bounds()
	h.read(w, r, workforceSQL, a, b, businessDate(now).Format(time.DateOnly))
}

func number(q url.Values, name string, defaultValue, lower, upper int) (int, bool) {
	if !q.Has(name) {
		return defaultValue, true
	}
	v, err := strconv.Atoi(q.Get(name))
	return v, err == nil && v >= lower && v <= upper
}

func (h *Handler) Calendar(w http.ResponseWriter, r *http.Request) {
	if !validQuery(r, "from", "to", "q", "offset", "limit", "status", "staff", "future") {
		badFilter(w)
		return
	}
	q := r.URL.Query()
	status, staff, future := q.Get("status"), q.Get("staff"), q.Get("future")
	search := strings.TrimSpace(q.Get("q"))
	offset, validOffset := number(q, "offset", 0, 0, 1000000)
	limit, validLimit := number(q, "limit", 25, 1, 100)
	if !validOffset || !validLimit || !utf8.ValidString(search) || utf8.RuneCountInString(search) > 255 || strings.IndexByte(search, 0) >= 0 ||
		(status != "" && status != "upcoming" && status != "running" && status != "completed") ||
		(staff != "" && staff != "assigned" && staff != "unassigned" && staff != "regular" && staff != "serving" && staff != "repeat") ||
		(future != "" && future != "true" && future != "false") {
		badFilter(w)
		return
	}
	var span dateSpan
	if q.Has("from") || q.Has("to") {
		var err error
		span, err = parseSpan(q)
		if err != nil || span.days() > 366 {
			badFilter(w)
			return
		}
	}
	a, b := span.bounds()
	h.read(w, r, calendarSQL, a, b, status, staff, future == "true", search, offset, limit, businessDate(time.Now()).Format(time.DateOnly))
}

func (h *Handler) Upcoming(w http.ResponseWriter, r *http.Request) {
	if !validQuery(r) {
		badFilter(w)
		return
	}
	h.read(w, r, upcomingSQL, businessDate(time.Now()).Format(time.DateOnly))
}
