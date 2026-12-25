package dashboard

import (
	"net/http/httptest"
	"net/url"
	"testing"
	"time"
)

func TestBusinessComparisons(t *testing.T) {
	cases := []struct{ now, query, a, b, c, d string }{
		{"2026-12-24T12:00:00Z", "compare=wow", "2026-12-21", "2026-12-24", "2026-12-14", "2026-12-17"},
		{"2026-12-24T12:00:00Z", "compare=mom", "2026-12-01", "2026-12-24", "2026-11-01", "2026-11-24"},
		{"2026-12-24T12:00:00Z", "compare=yoy", "2026-12-01", "2026-12-24", "2025-12-01", "2025-12-24"},
		{"2024-02-29T02:00:00Z", "compare=yoy", "2024-02-01", "2024-02-29", "2023-02-01", "2023-02-28"},
		{"2024-03-31T12:00:00Z", "period=this_month", "2024-03-01", "2024-03-31", "2024-02-01", "2024-02-29"},
		{"2024-03-30T12:00:00Z", "period=last_month", "2024-02-01", "2024-02-29", "2024-01-01", "2024-01-31"},
		{"2026-03-31T18:29:59Z", "period=financial_year", "2025-04-01", "2026-03-31", "2024-04-01", "2025-03-31"},
		{"2026-03-31T18:30:00Z", "period=financial_year", "2026-04-01", "2026-04-01", "2025-04-01", "2025-04-01"},
		{"2026-12-31T18:30:00Z", "period=this_year", "2027-01-01", "2027-01-01", "2026-01-01", "2026-01-01"},
		{"2025-01-01T10:00:00Z", "period=last_year", "2024-01-01", "2024-12-31", "2023-01-01", "2023-12-31"},
		{"2025-01-01T10:00:00Z", "period=last_week", "2024-12-23", "2024-12-29", "2024-12-16", "2024-12-22"},
		{"2025-01-01T10:00:00Z", "period=custom&from=2024-12-30&to=2025-01-01", "2024-12-30", "2025-01-01", "2024-12-27", "2024-12-29"},
	}
	for _, c := range cases {
		t.Run(c.query, func(t *testing.T) {
			now, err := time.Parse(time.RFC3339, c.now)
			if err != nil {
				t.Fatal(err)
			}
			q, _ := url.ParseQuery(c.query)
			span, err := resolve(q, now)
			a, b := span.current.bounds()
			prev, end := span.previous.bounds()
			if err != nil || a != c.a || b != c.b || prev != c.c || end != c.d {
				t.Fatalf("got %v—%v vs %v—%v (%v)", a, b, prev, end, err)
			}
		})
	}
}

func TestRejectInvalidDashboardFilters(t *testing.T) {
	h := NewHandler(nil)
	for _, q := range []string{"period=custom&from=2025-02-29&to=2025-03-01", "period=custom&from=2026-08-01&to=2026-07-01", "period=other", "period=custom", "compare=total", "basis=cash", "period=today&from=2025-09-01"} {
		rec := httptest.NewRecorder()
		h.Analytics(rec, httptest.NewRequest("GET", "/?"+q, nil))
		if rec.Code != 400 {
			t.Errorf("%s got %d", q, rec.Code)
		}
	}
	for _, q := range []string{"limit=101", "offset=-1", "staff=both", "status=cancelled", "from=2020-01-01&to=2021-01-01", "from=2024-01-01", "future=maybe", "q=%ff"} {
		rec := httptest.NewRecorder()
		h.Calendar(rec, httptest.NewRequest("GET", "/?"+q, nil))
		if rec.Code != 400 {
			t.Errorf("%s got %d", q, rec.Code)
		}
	}
}
