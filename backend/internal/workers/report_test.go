package workers

import (
	"context"
	"encoding/json"
	"net/url"
	"testing"
	"time"
)

func TestReportPeriods(t *testing.T) {
	now := time.Date(2024, 2, 29, 18, 30, 0, 0, time.UTC)
	for _, tc := range []struct{ p, from, to string }{
		{"today", "2024-03-01", "2024-03-01"}, {"this_week", "2024-02-26", "2024-03-03"}, {"last_week", "2024-02-19", "2024-02-25"},
		{"this_month", "2024-03-01", "2024-03-31"}, {"last_month", "2024-02-01", "2024-02-29"},
		{"this_year", "2024-01-01", "2024-12-31"}, {"last_year", "2023-01-01", "2023-12-31"},
	} {
		r, err := resolveRange(now, url.Values{"period": {tc.p}})
		if err != nil || *r.From != tc.from || *r.To != tc.to {
			t.Errorf("%s: %+v %v", tc.p, r, err)
		}
	}
	r, _ := resolveRange(now.Add(-time.Second), nil)
	if *r.To != "2024-02-29" {
		t.Fatal("incorrect IST boundary")
	}
}

func TestReportValidation(t *testing.T) {
	h := newWorkerTestHandler(NewService(nil), 1, "owner")
	for _, path := range []string{"summary?period=no", "summary?period=custom", "summary?period=custom&from=2023-02-29&to=2024-02-29",
		"summary?period=custom&from=2023-02-02&to=2023-02-01", "summary?from=2023-01-01", "summary?period=this_week&period=this_month",
		"summary?page=1", "rankings?sort=earned%3B", "rankings?page=0", "directory?page_size=101", "outstanding?filter=earned", "1/events?sort=bad", "1/payments?search=x"} {
		assertWorkerAPIError(t, executeWorkerRequest(h, "GET", "/api/v1/workers/"+path, ""), 400, "INVALID_REQUEST")
	}
	for _, path := range []string{"0/summary", "abc/events", "-1/payments", "1/other", "summary/summary"} {
		assertWorkerAPIError(t, executeWorkerRequest(h, "GET", "/api/v1/workers/"+path, ""), 404, "NOT_FOUND")
	}
	for _, tc := range []struct {
		id           int64
		role, method string
		code         int
	}{
		{0, "", "GET", 401}, {1, "supervisor", "POST", 403}, {1, "other", "GET", 403}, {1, "owner", "PUT", 405},
	} {
		rec := executeWorkerRequest(newWorkerTestHandler(nil, tc.id, tc.role), tc.method, "/api/v1/workers/summary", "")
		if rec.Code != tc.code {
			t.Error(rec.Code)
		}
	}
}

func TestWorkforcePostgresIntegration(t *testing.T) {
	db := openWorkerIntegrationDB(t)
	s := NewService(NewRepository(db))
	s.now = func() time.Time { return time.Date(2026, 12, 18, 12, 0, 0, 0, time.UTC) }
	ctx := context.Background()
	report := func(kind string, id int64, params string) any {
		t.Helper()
		v, err := url.ParseQuery(params)
		if err != nil {
			t.Fatal(err)
		}
		r, err := s.report(ctx, kind, id, v)
		if err != nil {
			t.Fatal(err)
		}
		return r
	}
	summary := func(id int64, p string) WorkforceSummary {
		return report("summary", id, "period="+p).(WorkforceSummary)
	}
	empty := summary(0, "all_time")
	if empty.Total != 0 || empty.Average != "0.00" || empty.Outstanding != "0.00" || empty.EarnedWages != "0.00" {
		t.Fatal(empty)
	}
	seed := func(query string) {
		t.Helper()
		if _, err := db.ExecContext(ctx, query); err != nil {
			t.Fatal(err)
		}
	}
	seed(`
 INSERT INTO workers(name,default_role,active) VALUES ('Ramesh','Cook',true),('Suresh','Helper',false),('Raju','Driver',true);
 INSERT INTO events(title,event_date,venue,guest_count,status) VALUES
 ('Reception','2026-11-30','A',10,'completed'),('Wedding','2026-12-01','B',20,'completed'),('Upcoming','2027-01-02','C',30,'upcoming');
 INSERT INTO event_workers(event_id,worker_id,work_role,agreed_wage,earned_wage) VALUES
 (1,1,'Cook',2000,2000),(2,1,'Cook',3000,3000),(2,2,'Helper',1500,1500),(3,3,'Driver',1200,null);
 INSERT INTO worker_payments(event_worker_id,amount,payment_date,payment_method,request_id) VALUES
 (1,500,'2026-12-02','cash',gen_random_uuid()),(1,1000,'2026-12-03','upi',gen_random_uuid()),
 (2,1000,'2026-12-03','cash',gen_random_uuid()),(3,1500,'2026-12-04','cash',gen_random_uuid())`)
	for _, tc := range []struct {
		id                                            int64
		p, earned, allocated, cash, pending, lifetime string
		worked, unconfirmed                           int
	}{
		{0, "all_time", "6500.00", "4000.00", "4000.00", "2500.00", "2500.00", 2, 1},
		{1, "all_time", "5000.00", "2500.00", "2500.00", "2500.00", "2500.00", 2, 0},
		{2, "all_time", "1500.00", "1500.00", "1500.00", "0.00", "0.00", 1, 0},
		{3, "all_time", "0.00", "0.00", "0.00", "0.00", "0.00", 0, 1},
		{0, "this_month", "4500.00", "2500.00", "4000.00", "2000.00", "2500.00", 1, 0},
		{0, "last_month", "2000.00", "1500.00", "0.00", "500.00", "2500.00", 1, 0},
		{0, "last_year", "0.00", "0.00", "0.00", "0.00", "2500.00", 0, 0},
	} {
		r := summary(tc.id, tc.p)
		if r.EarnedWages != tc.earned || r.AllocatedPaid != tc.allocated || r.CashPaid != tc.cash || r.Outstanding != tc.pending || r.AllOutstanding != tc.lifetime || r.WorkedEvents != tc.worked || r.UnconfirmedAssignments != tc.unconfirmed {
			t.Fatalf("%+v: %+v", tc, r)
		}
	}
	directory := report("directory", 0, "period=this_month&sort=earned").(ReportPage[WorkerRow])
	if len(directory.Items) != 3 || directory.Items[0].Worker.Name != "Ramesh" || directory.Items[1].Worker.Name != "Suresh" || *directory.Items[2].LatestTitle != "Upcoming" || *directory.Items[2].LatestCost != "1200.00" {
		t.Fatal(directory)
	}
	if p := summary(1, "today").Earnings; p != (PeriodEarnings{"0.00", "0.00", "3000.00", "5000.00", "5000.00"}) {
		t.Fatal(p)
	}
	all := summary(0, "all_time")
	if all.WageCost != "7700.00" || all.UnconfirmedAgreed != "1200.00" || all.Average != "2166.67" || all.WorkedWorkers != 2 || all.AssignedWorkers != 3 || all.Active != 2 || all.Inactive != 1 || all.Assignments != 4 || all.ConfirmedAssignments != 3 {
		t.Fatal(all)
	}
	for _, sort := range []string{"worked", "earned", "allocated", "average", "outstanding", "cash"} {
		rows := report("rankings", 0, "period=all_time&sort="+sort+"&page_size=1").(ReportPage[WorkerRow])
		if len(rows.Items) != 1 || rows.Items[0].Worker.Name != "Ramesh" || rows.Items[0].Rank != 1 {
			t.Fatal(rows)
		}
	}
	rows := report("rankings", 0, "period=all_time&page_size=1&page=2").(ReportPage[WorkerRow])
	if rows.Items[0].Worker.Active || rows.Items[0].Rank != 2 || rows.Pagination.Total != 2 {
		t.Fatal(rows)
	}
	debts := report("outstanding", 0, "period=all_time&sort=oldest").(ReportPage[WorkerRow])
	if len(debts.Items) != 1 || debts.Items[0].Partial != 2 || *debts.Items[0].Oldest != "2026-11-30" {
		t.Fatal(debts)
	}
	if report("directory", 0, "search=%27+OR+true+--").(ReportPage[WorkerRow]).Pagination.Total != 0 {
		t.Fatal("search must be literal")
	}
	if report("directory", 0, "filter=inactive&search=helper").(ReportPage[WorkerRow]).Pagination.Total != 1 {
		t.Fatal("role search")
	}
	events := report("events", 0, "period=all_time&filter=unconfirmed&sort=recent").(ReportPage[AssignmentHistory])
	if len(events.Items) != 1 || events.Items[0].PendingAmount != nil || events.Items[0].WorkerID != 3 {
		t.Fatal(events)
	}
	if report("events", 1, "period=all_time&filter=outstanding").(ReportPage[AssignmentHistory]).Pagination.Total != 2 {
		t.Fatal("outstanding history")
	}
	payments := report("payments", 1, "page_size=2").(ReportPage[PaymentHistory])
	if payments.Pagination.Total != 3 || payments.Items[0].RequestID == "" || payments.Items[0].EventID != 2 {
		t.Fatal(payments)
	}
	trend := report("earnings", 1, "period=this_year").(EarningsTrend)
	if len(trend.Items) != 12 || trend.Items[0].Cash != "0.00" || trend.Items[10].Earned != "2000.00" || trend.Items[11].Cash != "2500.00" {
		t.Fatal(trend)
	}
	if len(report("earnings", 0, "period=this_week").(EarningsTrend).Items) != 7 {
		t.Fatal("week buckets")
	}
	for _, role := range []string{"owner", "supervisor"} {
		h := newWorkerTestHandler(s, 1, role)
		for _, path := range []string{"", "1", "summary", "directory", "outstanding", "rankings", "events", "earnings", "1/summary", "1/events", "1/payments", "1/earnings"} {
			url := "/api/v1/workers"
			if path != "" {
				url += "/" + path
			}
			rec := executeWorkerRequest(h, "GET", url, "")
			var data struct {
				Data json.RawMessage `json:"data"`
			}
			if rec.Code != 200 || json.Unmarshal(rec.Body.Bytes(), &data) != nil || len(data.Data) == 0 {
				t.Fatalf("%s: %s", url, rec.Body.String())
			}
		}
		assertWorkerAPIError(t, executeWorkerRequest(h, "GET", "/api/v1/workers/999/summary", ""), 404, "NOT_FOUND")
	}
	seed(`INSERT INTO event_workers(event_id,worker_id,work_role,agreed_wage,earned_wage) VALUES
 (1,3,'Driver',500,0),(3,2,'Helper',100,100.01),(3,1,'Cook',100,100.01);
 INSERT INTO worker_payments(event_worker_id,amount,payment_date,payment_method,request_id) VALUES (1,0.01,'2027-01-01','upi',gen_random_uuid())`)
	zero := summary(3, "all_time")
	if zero.WorkedEvents != 1 || zero.UnconfirmedAssignments != 1 || zero.ConfirmedAssignments != 1 || zero.Outstanding != "0.00" {
		t.Fatal(zero)
	}
	if summary(1, "this_year").Outstanding != "2499.99" || summary(1, "all_time").WorkedEvents != 2 {
		t.Fatal("cross-year or future work")
	}
	tied := report("rankings", 0, "period=custom&from=2027-01-01&to=2027-01-31").(ReportPage[WorkerRow])
	if len(tied.Items) != 2 || tied.Items[0].Worker.ID != 1 || tied.Items[1].Worker.ID != 2 || tied.Items[0].Unpaid != 1 || tied.Items[0].CashPaid != "0.01" {
		t.Fatal(tied)
	}
	plan, err := db.QueryContext(ctx, "EXPLAIN (ANALYZE, BUFFERS) "+ledgerSQL+" SELECT "+metricSQL+" FROM ledger l", nil, nil, 0, "2026-12-18")
	if err != nil {
		t.Fatal(err)
	}
	defer plan.Close()
	for plan.Next() {
		var line string
		if err := plan.Scan(&line); err != nil {
			t.Fatal(err)
		}
		t.Log(line)
	}
	if err := plan.Err(); err != nil {
		t.Fatal(err)
	}
}
