package app

import (
	"errors"
	"fmt"
	"net/http"
	"strings"
	"testing"
	"time"

	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/events"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/finance"
)

func TestEventMutations(t *testing.T) {
	db, c := newAuthenticatedAPI(t)
	owner, _ := c.login("integration_owner", ownerPassword)
	supervisor, _ := c.login("integration_supervisor", supervisorPassword)
	var original, edited events.Event
	c.request("POST", "/api/v1/events", owner, fields{"title": "Original", "event_date": "2026-05-01", "venue": "Hall", "guest_count": 42}, 201, &original)
	path := fmt.Sprintf("/api/v1/events/%d", original.ID)
	body := fields{"guest_count": 0}
	c.request("PATCH", path, "", body, 401, nil)
	c.request("PATCH", path, supervisor, body, 403, nil)
	c.request("DELETE", path, supervisor, nil, 403, nil)
	for _, bad := range []string{"0", "-1", "abc", "9223372036854775808"} {
		c.request("PATCH", "/api/v1/events/"+bad, owner, body, 400, nil)
	}
	c.request("PATCH", "/api/v1/events/999999", owner, body, 404, nil)
	for _, invalid := range []fields{
		{}, {"title": "  "}, {"venue": " "}, {"title": strings.Repeat("క", 256)}, {"venue": strings.Repeat("x", 256)},
		{"venue": "\x00"}, {"event_date": "1899-01-01"}, {"event_date": "2101-01-01"}, {"event_date": "2023-02-29"},
		{"event_date": "15/01/2027"}, {"guest_count": -1}, {"guest_count": 2147483648}, {"guest_count": 2.1},
		{"title": nil, "guest_count": 0}, {"guest_count": nil}, {"status": "running"}, {"id": 3}, {"unknown": false},
	} {
		c.request("PATCH", path, owner, invalid, 400, nil)
	}
	c.request("PATCH", path, owner, body, 200, &edited)
	if edited.ID != original.ID || edited.Title != original.Title || edited.EventDate != original.EventDate || edited.Venue != original.Venue || edited.GuestCount != 0 || edited.Status != original.Status || !edited.UpdatedAt.After(original.UpdatedAt) {
		t.Fatal(edited)
	}
	req, err := http.NewRequest("PATCH", c.baseURL+path, strings.NewReader(`{"title":"Stale"}`))
	if err != nil {
		t.Fatal(err)
	}
	req.Header.Set("Authorization", "Bearer "+owner)
	req.Header.Set("If-Match", fmt.Sprintf("%q", original.UpdatedAt.Format(time.RFC3339Nano)))
	res, err := c.client.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	res.Body.Close()
	if res.StatusCode != 409 {
		t.Fatal(res.Status)
	}
	change := func(status string, code int) {
		t.Helper()
		c.request("PATCH", path+"/status", owner, fields{"status": status}, code, nil)
	}
	change("upcoming", 409)
	change("completed", 409)
	change("running", 200)
	change("running", 409)
	change("upcoming", 200)
	change("running", 200)
	change("completed", 200)
	change("completed", 409)
	change("upcoming", 409)
	c.request("PATCH", path, owner, fields{"title": " Wedding ", "venue": " Banquet Hall ", "event_date": "2000-02-29", "guest_count": 2147483647}, 200, &edited)
	if edited.ID != original.ID || edited.CreatedAt != original.CreatedAt || edited.Status != "completed" || edited.EventDate != "2000-02-29" || edited.Title != "Wedding" || edited.Venue != "Banquet Hall" || edited.GuestCount != 2147483647 {
		t.Fatal(edited)
	}
	// Two clients with the same snapshot may not both commit.
	repo := events.NewRepository(db)
	result := make(chan error, 2)
	for range 2 {
		go func() { _, err := repo.UpdateStatus(t.Context(), edited, events.StatusRunning); result <- err }()
	}
	a, b := <-result, <-result
	if !(a == nil && errors.Is(b, events.ErrConflict) || b == nil && errors.Is(a, events.ErrConflict)) {
		t.Fatalf("unexpected concurrent results %v %v", a, b)
	}
	change("completed", 200)
	if _, err := repo.UpdateStatus(t.Context(), edited, events.StatusRunning); !errors.Is(err, events.ErrConflict) {
		t.Fatal("stale version accepted")
	}
	c.request("DELETE", path, owner, nil, 204, nil)
	c.request("GET", path, owner, nil, 404, nil)
}

func TestEventProtectedHistory(t *testing.T) {
	db, c := newAuthenticatedAPI(t)
	owner, _ := c.login("integration_owner", ownerPassword)
	newEvent := func() (int64, string) {
		var e events.Event
		c.request("POST", "/api/v1/events", owner, fields{"title": "Reception", "event_date": "2024-01-07", "venue": "Hall", "guest_count": 50}, 201, &e)
		return e.ID, fmt.Sprintf("/api/v1/events/%d", e.ID)
	}
	for _, kind := range []string{"income", "expenses", "serving"} {
		_, path := newEvent()
		entry := fields{"description": "Advance", "amount": "500.00"}
		if kind == "serving" {
			entry = fields{"headcount": 3, "wage_per_person": "500"}
		}
		c.request("POST", path+"/"+kind, owner, entry, 201, nil)
		c.request("DELETE", path, owner, nil, 409, nil)
		c.request("GET", path, owner, nil, 200, nil)
	}
	id, path := newEvent()
	var worker, assignment fields
	c.request("POST", "/api/v1/workers", owner, fields{"name": "Chef", "default_role": "Kitchen"}, 201, &worker)
	c.request("POST", path+"/workers", owner, fields{"worker_id": worker["id"], "work_role": "Kitchen", "agreed_wage": "800"}, 201, &assignment)
	c.request("DELETE", path, owner, nil, 409, nil)
	link := fmt.Sprintf("/api/v1/event-workers/%.0f", assignment["id"])
	c.request("PUT", link, owner, fields{"work_role": "Kitchen", "agreed_wage": "800", "earned_wage": "750"}, 200, nil)
	c.request("POST", link+"/payments", owner, fields{"payment_method": "cash", "payment_date": "2024-01-09", "amount": "250", "request_id": "52310000-0000-4000-8000-000000000002"}, 201, nil)
	c.request("DELETE", path, owner, nil, 409, nil)
	c.request("POST", path+"/income", owner, fields{"description": "Advance", "amount": "2500"}, 201, nil)
	c.request("POST", path+"/expenses", owner, fields{"description": "Food", "amount": "300"}, 201, nil)
	for _, status := range []string{"running", "completed", "running", "completed", "running", "completed"} {
		c.request("PATCH", path+"/status", owner, fields{"status": status}, 200, nil)
	}
	c.request("PATCH", path, owner, fields{"event_date": "2023-12-31", "title": "Updated"}, 200, nil)
	c.request("DELETE", path, owner, nil, 409, nil)
	var f finance.Financials
	c.request("GET", path+"/financials", owner, nil, 200, &f)
	if f.Profit != "1450.00" || len(f.Income) != 1 || len(f.Expenses) != 2 {
		t.Fatal(f)
	}
	var ok bool
	err := db.QueryRow(`SELECT count(*)=1 AND sum(p.amount)=250 AND min(p.payment_date)='2024-01-09' AND sum(w.earned_wage)=750
        FROM worker_payments p JOIN event_workers w ON w.id=p.event_worker_id JOIN events e ON w.event_id=e.id
        WHERE e.id=$1 AND e.event_date='2023-12-31' AND e.status='completed'`, id).Scan(&ok)
	if err != nil || !ok {
		t.Fatalf("worker history changed: %v", err)
	}
	var stats fields
	c.request("GET", "/api/v1/dashboard/workforce?period=custom&from=2023-12-31&to=2023-12-31", owner, nil, 200, &stats)
	if stats["allocated"] != "250.00" || stats["outstanding"] != "500.00" || stats["paid_in_period"] != "0.00" {
		t.Fatal(stats)
	}

	get := func(url string) fields {
		t.Helper()
		var data fields
		c.request("GET", "/api/v1/"+url, owner, nil, 200, &data)
		return data
	}
	workerPath := fmt.Sprintf("workers/%.0f/", worker["id"])
	requireValues(t, get("dashboard/calendar?from=2023-12-31&to=2023-12-31"), fields{"completed": 1, "total": 1, "regular_assignments": 1})
	requireValues(t, get("dashboard/analytics?period=custom&from=2023-12-31&to=2023-12-31")["current"].(fields), fields{"profit": "1450.00"})
	requireValues(t, get(workerPath + "summary?period=all_time")["earnings_by_period"].(fields), fields{"this_week": "0.00", "this_month": "0.00", "this_year": "0.00"})
	today := time.Now().UTC().Add(330 * time.Minute).Format(time.DateOnly)
	c.request("PATCH", path, owner, fields{"event_date": today}, 200, nil)
	requireValues(t, get("dashboard/calendar?from=2023-12-31&to=2023-12-31"), fields{"total": 0})
	requireValues(t, get("dashboard/summary?from="+today+"&to="+today), fields{"event_count": 1, "completed_count": 1, "profit": "1450.00"})
	summary := get(workerPath + "summary?period=today")
	requireValues(t, summary, fields{"assigned_events": 1, "worked_events": 1, "outstanding_amount": "500.00", "cash_paid_in_period": "0.00"})
	requireValues(t, summary["earnings_by_period"].(fields), fields{"this_week": "750.00", "this_month": "750.00", "this_year": "750.00", "all_time": "750.00"})
	history := get(workerPath + "events?period=today")["items"].([]any)
	if len(history) != 1 {
		t.Fatal(history)
	}
	requireValues(t, history[0].(fields), fields{"event_title": "Updated", "event_status": "completed", "event_date": today})
	requireValues(t, get(workerPath+"summary?period=custom&from=2024-01-09&to=2024-01-09"), fields{"cash_paid_in_period": "250.00", "earned_wages": "0.00"})
}
