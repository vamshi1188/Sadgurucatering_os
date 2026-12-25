package workers

import (
	"context"
	"errors"
	"fmt"
	"net/url"
	"strings"
	"testing"
	"time"
)

func TestServingValidation(t *testing.T) {
	h := newWorkerTestHandler(NewService(nil), 1, "owner")
	for _, body := range []string{
		`{"headcount":0,"wage_per_person":"100"}`,
		`{"headcount":1,"wage_per_person":"0.001"}`,
		`{"headcount":2,"wage_per_person":"9999999999.99"}`,
		`{"headcount":1,"wage_per_person":"NaN"}`,
		`{"headcount":1,"wage_per_person":"0"}`,
		`{"headcount":100001,"wage_per_person":"1"}`,
		`{"headcount":1,"wage_per_person":"1","name":"unknown"}`,
	} {
		assertWorkerAPIError(t, executeWorkerRequest(h, "POST", "/api/v1/events/1/serving", body), 400, "INVALID_REQUEST")
	}
	for _, path := range []string{"report?sort=invalid", "report?period=custom&from=2026-12-10&to=2026-11-10", "1/payments?page=0", "1/payments?request_id=invalid", "payments?page_size=101"} {
		assertWorkerAPIError(t, executeWorkerRequest(h, "GET", "/api/v1/serving/"+path, ""), 400, "INVALID_REQUEST")
	}
	for _, path := range []string{"serving/1/payments", "event-workers/1/payments"} {
		assertWorkerAPIError(t, executeWorkerRequest(h, "POST", "/api/v1/"+path, `{"payer":"other"}`), 400, "INVALID_REQUEST")
	}
}

func TestServingWorkflowPostgres(t *testing.T) {
	db := openWorkerIntegrationDB(t)
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	event, actor := createIntegrationFixtures(t, ctx, db)
	repo := NewRepository(db)
	s := NewService(repo)
	s.now = func() time.Time { return time.Date(2027, 1, 1, 0, 0, 0, 0, time.UTC) }
	h := newWorkerTestHandler(s, actor, "owner")
	supervisor := newWorkerTestHandler(s, actor, "supervisor")
	for _, path := range []string{"events/1/serving", "serving/1/confirm", "serving/1/payments"} {
		if rec := executeWorkerRequest(supervisor, "POST", "/api/v1/"+path, "{}"); rec.Code != 403 {
			t.Fatal(path, rec.Body.String())
		}
	}
	check := func(method, path, body string, status int, expected string) {
		t.Helper()
		rec := executeWorkerRequest(h, method, "/api/v1/"+path, body)
		if rec.Code != status || !strings.Contains(rec.Body.String(), expected) {
			t.Fatalf("%s: got %d %s", path, rec.Code, rec.Body.String())
		}
	}
	check("GET", "events/1/serving", "", 200, `"group":null`)
	check("GET", "events/2/serving", "", 404, "")
	check("POST", "events/2/serving", `{"headcount":8,"wage_per_person":"800"}`, 404, "")
	// Failed inserts can consume sequence numbers.
	g, err := repo.saveServing(ctx, event, actor, servingInput{Headcount: 8, Rate: "800"})
	if err != nil || g.Cost != "6400.00" || g.Pending != nil {
		t.Fatal(g, err)
	}
	group := fmt.Sprintf("serving/%d", g.ID)
	check("POST", "events/1/serving", `{"headcount":9,"wage_per_person":"800"}`, 409, "")
	check("PUT", group, `{"headcount":9,"wage_per_person":"800","version":1}`, 200, `"wage_cost":"7200.00"`)
	check("POST", group+"/confirm", `{"version":1}`, 409, "")
	report := func(sort string) servingStats {
		t.Helper()
		data, err := s.report(ctx, "serving", 0, url.Values{"period": {"custom"}, "from": {"2026-12-01"}, "to": {"2026-12-31"}, "sort": {sort}})
		if err != nil {
			t.Fatal(err)
		}
		return data.(servingStats)
	}
	if r := report("date"); r.Estimated != "7200.00" || r.Unconfirmed != 9 || r.Outstanding != "0.00" || r.Items[0].Confirmed {
		t.Fatal(r)
	}
	owner := "me"
	p := RecordPaymentInput{Amount: "3200", Payer: &owner, PaymentDate: "2027-01-01", PaymentMethod: "upi", RequestID: testRequestID}
	pay := func(input RecordPaymentInput) (WorkerPayment, error) { return s.pay(ctx, g.ID, input, actor, true) }
	if _, err = pay(p); !errors.Is(err, ErrWageNotConfirmed) {
		t.Fatal(err)
	}
	check("POST", group+"/confirm", `{"version":2}`, 200, `"confirmed":true`)
	check("PUT", group, `{"headcount":1,"wage_per_person":"1","version":3}`, 409, "")
	first, err := pay(p)
	if err != nil || first.Amount != "3200.00" || *first.Payer != owner || first.GroupID != g.ID {
		t.Fatal(first, err)
	}
	if retry, err := pay(p); err != nil || retry.ID != first.ID {
		t.Fatal(retry, err)
	}
	other := p
	other.Payer = nil
	if _, err := pay(other); !errors.Is(err, ErrPaymentConflict) {
		t.Fatal(err)
	}
	other = p
	other.Amount = "1"
	if _, err := pay(other); !errors.Is(err, ErrPaymentConflict) {
		t.Fatal(err)
	}
	check("GET", group+"/payments?request_id="+testRequestID, "", 200, `"payer":"me"`)
	check("GET", "serving/payments?period=all_time", "", 200, `"group_id":`)
	rec := executeWorkerRequest(supervisor, "GET", "/api/v1/"+group+"/payments", "")
	if rec.Code != 200 || strings.Contains(rec.Body.String(), "payer") {
		t.Fatal(rec.Body.String())
	}
	check("GET", "events/1/serving", "", 200, `"pending_amount":"4000.00"`)
	for _, sort := range []string{"headcount", "wages", "rate", "outstanding", "date"} {
		r := report(sort)
		if r.Events != 1 || r.Assignments != 9 || r.Confirmed != "7200.00" || r.Paid != "3200.00" || r.Cash != "0.00" || r.Outstanding != "4000.00" || *r.Average != "800.00" || len(r.Trend) != 1 || r.Trend[0].Confirmed != "7200.00" {
			t.Fatal(r)
		}
	}
	// Independent UUIDs sharing one outstanding balance.
	result := make(chan error, 2)
	for i := 1; i <= 2; i++ {
		go func(i int) {
			next := p
			next.Amount = "4000"
			next.Payer = nil
			next.RequestID = fmt.Sprintf("fb163f76-3af0-408d-b6a2-77366a480a5%d", i)
			_, err := pay(next)
			result <- err
		}(i)
	}
	one, two := <-result, <-result
	if !(one == nil && errors.Is(two, ErrOverpayment) || two == nil && errors.Is(one, ErrOverpayment)) {
		t.Fatal(one, two)
	}
	if retry, err := pay(p); err != nil || retry.ID != first.ID {
		t.Fatal(retry, err)
	}
	check("GET", "events/1/serving", "", 200, `"pending_amount":"0.00"`)
	if _, err := db.ExecContext(ctx, `
 INSERT INTO workers(name) VALUES ('Regular');
 INSERT INTO event_workers(event_id,worker_id,work_role,agreed_wage,earned_wage) VALUES(1,1,'Cook',5000,5000);
 INSERT INTO event_expenses(event_id,description,amount) VALUES(1,'Ingredients',25000);`); err != nil {
		t.Fatal(err)
	}
	dad := "dad"
	regular := p
	regular.Payer = &dad
	regular.RequestID = "ea1f19d5-99a8-48cb-962e-d245054388dc"
	if _, err = s.RecordPayment(ctx, 1, regular, actor); err != nil {
		t.Fatal(err)
	}
	regular.Payer = nil
	if _, err = s.RecordPayment(ctx, 1, regular, actor); !errors.Is(err, ErrPaymentConflict) {
		t.Fatal(err)
	}
	check("GET", "event-workers/1/payments", "", 200, `"payer":"dad"`)
	rec = executeWorkerRequest(supervisor, "GET", "/api/v1/event-workers/1/payments", "")
	if rec.Code != 200 || strings.Contains(rec.Body.String(), "payer") {
		t.Fatal(rec.Body.String())
	}
	var cost string
	var count, audit int
	err = db.QueryRowContext(ctx, `SELECT sum(amount),count(distinct id),(SELECT count(*) FROM serving_group_history) FROM event_expenses_with_wages`).Scan(&cost, &count, &audit)
	if err != nil || cost != "37200.00" || count != 3 || audit != 3 {
		t.Fatal(cost, count, audit, err)
	}
}
