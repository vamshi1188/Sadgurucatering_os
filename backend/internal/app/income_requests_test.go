package app

import (
	"fmt"
	"net/http"
	"testing"

	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/finance"
)

func TestIncomeRequestIdempotency(t *testing.T) {
	db, client := newAuthenticatedAPI(t)
	owner, _ := client.login("integration_owner", ownerPassword)
	supervisor, _ := client.login("integration_supervisor", supervisorPassword)
	var eventID, actor int64
	if err := db.QueryRow(`INSERT INTO events(title,event_date,venue,guest_count)
        VALUES('Retry fixture','2025-01-01','Hall',10) RETURNING id`).Scan(&eventID); err != nil {
		t.Fatal(err)
	}
	if err := db.QueryRow(`SELECT id FROM users WHERE username='integration_owner'`).Scan(&actor); err != nil {
		t.Fatal(err)
	}
	path := fmt.Sprintf("/api/v1/events/%d/income", eventID)
	key := "10000000-0000-4000-8000-000000000001"
	body := fields{"description": "Advance", "amount": "50000", "request_id": key}
	var a, b finance.Entry
	client.request(http.MethodPost, path, owner, body, 201, &a)
	body["amount"] = "50000.00"
	client.request(http.MethodPost, path, owner, body, 201, &b)
	if a != b {
		t.Fatalf("replay differs: %+v vs %+v", a, b)
	}
	body["amount"] = "51000"
	client.request(http.MethodPost, path, owner, body, 409, nil)
	body["amount"] = "50000"
	client.request(http.MethodPost, path, supervisor, body, 403, nil)
	client.request(http.MethodPost, path, owner, fields{"description": "Advance", "amount": "5", "request_id": "invalid"}, 400, nil)
	// Concurrent retries using the real PostgreSQL transaction path.
	service := finance.NewService(finance.NewRepository(db))
	const concurrentKey = "10000000-0000-4000-8000-000000000002"
	type result struct {
		entry finance.Entry
		err   error
	}
	ch := make(chan result, 8)
	for range 8 {
		go func() {
			e, err := service.AddIncomeOnce(t.Context(), actor, eventID, "Second", "10.01", concurrentKey)
			ch <- result{e, err}
		}()
	}
	var id int64
	for range 8 {
		r := <-ch
		if r.err != nil {
			t.Error(r.err)
			continue
		}
		if id == 0 {
			id = r.entry.ID
		}
		if r.entry.ID != id {
			t.Errorf("duplicate entry %d vs %d", r.entry.ID, id)
		}
	}
	// Same content, different request key is a genuinely different payment.
	body["request_id"] = "10000000-0000-4000-8000-000000000003"
	client.request(http.MethodPost, path, owner, body, 201, nil)
	// Old clients continue to work without request metadata.
	client.request(http.MethodPost, path, owner, fields{"description": "Legacy", "amount": "1.00"}, 201, nil)
	var count int
	var total string
	if err := db.QueryRow(`SELECT count(*),sum(amount)::text FROM event_income WHERE event_id=$1`, eventID).Scan(&count, &total); err != nil {
		t.Fatal(err)
	}
	if count != 4 || total != "100011.01" {
		t.Fatalf("expected four entries, got %d totalling %s", count, total)
	}
	client.request(http.MethodDelete, fmt.Sprintf("%s/%d", path, a.ID), owner, nil, 204, nil)
	body["request_id"] = key
	client.request(http.MethodPost, path, owner, body, 409, nil)
	if err := db.QueryRow(`SELECT count(*) FROM event_income WHERE event_id=$1`, eventID).Scan(&count); err != nil || count != 3 {
		t.Fatalf("deleted income recreated: count=%d err=%v", count, err)
	}
}
