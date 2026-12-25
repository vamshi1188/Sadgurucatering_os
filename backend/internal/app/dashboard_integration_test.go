package app

import (
	"fmt"
	"net/http"
	"testing"
	"time"

	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/finance"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/workers"
)

type fields = map[string]any

func TestDashboardAccountingJourney(t *testing.T) {
	_, client := newAuthenticatedAPI(t)
	owner, _ := client.login("integration_owner", ownerPassword)
	supervisor, _ := client.login("integration_supervisor", supervisorPassword)
	today := time.Now().UTC().Add(330 * time.Minute).Format(time.DateOnly)
	post := func(path string, input fields) fields {
		t.Helper()
		var data fields
		client.request("POST", "/api/v1/"+path, owner, input, 201, &data)
		return data
	}
	get := func(path string) fields {
		t.Helper()
		var data fields
		client.request("GET", "/api/v1/"+path, owner, nil, 200, &data)
		return data
	}
	check := func(data fields, want fields) {
		t.Helper()
		for k, v := range want {
			if fmt.Sprint(data[k]) != fmt.Sprint(v) {
				t.Fatalf("%s expected %v, got %v", k, v, data[k])
			}
		}
	}
	for _, name := range []string{"analytics", "workforce", "upcoming", "calendar"} {
		client.request("GET", "/api/v1/dashboard/"+name, "", nil, 401, nil)
		client.request("GET", "/api/v1/dashboard/"+name, supervisor, nil, 200, nil)
	}
	client.request("GET", "/api/v1/owners/statement", supervisor, nil, 403, nil)
	for _, path := range []string{"expenses", "settlements", "classify", "reversals"} {
		client.request("POST", "/api/v1/owners/"+path, supervisor, fields{}, 403, nil)
	}
	event := post("events", fields{"title": "Banquet", "event_date": today, "guest_count": 240, "venue": "Hall", "status": "upcoming"})
	base := fmt.Sprintf("events/%.0f", event["id"])
	post(base+"/income", fields{"description": "Income", "amount": "80000"})
	makePayment := func(id int, payer string) fields {
		f := fields{"payment_method": "cash", "request_id": fmt.Sprintf("19871106-7500-402a-8cf3-%012d", id)}
		if payer != "" {
			f["payer"] = payer
		}
		return f
	}
	expense := func(id int, payer, amount string) fields {
		f := makePayment(id, payer)
		f["description"], f["event_id"], f["expense_date"], f["amount"] = "Supplies", event["id"], today, amount
		return post("owners/expenses", f)
	}
	first := expense(1, "me", "10000")
	expense(2, "dad", "15000")
	worker := post("workers", fields{"name": "Cook", "default_role": "Kitchen"})
	assignment := post(base+"/workers", fields{"worker_id": worker["id"], "work_role": "Kitchen", "agreed_wage": "5000"})
	regular := fmt.Sprintf("event-workers/%.0f", assignment["id"])
	client.request("PUT", "/api/v1/"+regular, owner, fields{"work_role": "Kitchen", "agreed_wage": "5000", "earned_wage": "5000"}, 200, nil)
	group := post(base+"/serving", fields{"headcount": 9, "wage_per_person": "800"})
	serving := fmt.Sprintf("serving/%.0f", group["id"])
	check(get("dashboard/analytics")["current"].(fields), fields{"estimated": "7200.00", "profit": "42800.00"})
	check(get("finance/summary?basis=event"), fields{"has_wage_estimates": true})
	client.request("POST", "/api/v1/"+serving+"/confirm", owner, fields{"version": 1}, 200, nil)
	assertProfit := func() {
		t.Helper()
		check(get("dashboard/analytics")["current"].(fields), fields{"income": "80000.00", "expenses": "37200.00", "profit": "42800.00", "margin": "53.50", "estimated": "0.00"})
		check(get("finance/summary?basis=event"), fields{"total_expenses": "37200.00", "profit": "42800.00", "has_wage_estimates": false})
		var fin finance.Financials
		client.request("GET", "/api/v1/"+base+"/financials", owner, nil, 200, &fin)
		if fin.TotalExpenses != "37200.00" || fin.Profit != "42800.00" || len(fin.Expenses) != 4 {
			t.Fatal("event totals diverged")
		}
		ids := map[int64]bool{}
		for _, entry := range fin.Expenses {
			if ids[entry.ID] {
				t.Fatal("expense id collision")
			}
			ids[entry.ID] = true
		}
	}
	assertProfit()
	payment := func(path string, id int, payer, amount string) {
		f := makePayment(id, payer)
		f["payment_date"], f["amount"] = today, amount
		post(path+"/payments", f)
	}
	payment(serving, 3, "me", "3200")
	payment(serving, 3, "me", "3200")
	check(get("dashboard/workforce"), fields{"events": 1, "regular_assignments": 1, "serving_assignments": 9, "unique_workers": 1, "confirmed": "12200.00", "allocated": "3200.00", "outstanding": "9000.00"})
	check(get("serving/report?period=all_time"), fields{"events": 1, "confirmed": "7200.00", "allocated": "3200.00", "outstanding": "4000.00"})
	check(get("dashboard/analytics?basis=transaction")["current"].(fields), fields{"expenses": "28200.00"})
	check(get("dashboard/calendar?from="+today+"&to="+today), fields{"guests": 240, "total": 1, "assigned": 1, "serving_assignments": 9, "regular_assignments": 1})
	statement := func(q string) fields { return get("owners/statement" + q)["summary"].(fields) }
	check(statement("?payer=me"), fields{"current": "13200.00"})
	check(statement("?payer=dad"), fields{"current": "15000.00"})
	check(statement(""), fields{"current": "28200.00", "manual": "25000.00", "workforce": "3200.00"})
	claims := get("owners/statement?payer=me&mode=pending")["page"].(fields)["rows"].([]any)
	var claim any
	for _, row := range claims {
		if row.(fields)["expense_id"] == first["id"] {
			claim = row.(fields)["claim_id"]
		}
	}
	if claim == nil {
		t.Fatal("manual claim missing")
	}
	settle := makePayment(4, "me")
	settle["payment_date"], settle["allocations"] = today, []fields{{"claim_id": claim, "amount": "5000"}}
	post("owners/settlements", settle)
	post("owners/settlements", settle)
	check(statement("?payer=me"), fields{"current": "8200.00"})
	check(statement(""), fields{"current": "23200.00", "received": "5000.00"})
	client.request("DELETE", fmt.Sprintf("/api/v1/%s/expenses/%.0f", base, first["id"]), owner, nil, http.StatusConflict, nil)
	client.request("DELETE", "/api/v1/"+base, owner, nil, http.StatusConflict, nil)
	assertProfit()
	payment(regular, 5, "dad", "5000")
	payment(serving, 6, "", "4000")
	check(statement("?payer=dad"), fields{"current": "20000.00"})
	check(get("dashboard/workforce"), fields{"outstanding": "0.00", "settled_percent": "100.00"})
	var history []workers.WorkerPayment
	client.request("GET", "/api/v1/"+regular+"/payments", supervisor, nil, 200, &history)
	if len(history) != 1 || history[0].Payer != nil {
		t.Fatal("supervisor sees private attribution")
	}
	assertProfit()
	client.request("POST", "/api/v1/auth/logout", owner, nil, http.StatusOK, nil)
	client.request("GET", "/api/v1/dashboard/workforce", owner, nil, 401, nil)
}
