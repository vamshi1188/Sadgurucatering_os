package app

import (
	"database/sql"
	"net/http"
	"testing"
	"time"
)

// Each fixture owns its schema, with no inherited balances or system dates
// from a shared business database. All assertions go through authenticated HTTP.
func dashboardFixture(t *testing.T) (*sql.DB, func(string) fields) {
	t.Helper()
	db, client := newAuthenticatedAPI(t)
	token, _ := client.login("integration_supervisor", supervisorPassword)
	return db, func(path string) fields {
		t.Helper()
		var result fields
		client.request(http.MethodGet, "/api/v1/dashboard/"+path, token, nil, http.StatusOK, &result)
		return result
	}
}

func requireValues(t *testing.T, row fields, want fields) {
	t.Helper()
	for key, expected := range want {
		if n, ok := expected.(int); ok {
			// The HTTP test client unmarshals JSON counts as numbers.
			expected = float64(n)
		}
		if actual, found := row[key]; !found || expected != actual {
			t.Errorf("%s got %v (present %v), want %v", key, actual, found, expected)
		}
	}
}

func TestDashboardElapsedComparisons(t *testing.T) {
	// Build fixtures around the Indian business day. Each prior period has
	// a row immediately before its start that must stay outside the window.
	for _, compare := range []string{"wow", "mom", "yoy"} {
		t.Run(compare, func(t *testing.T) {
			db, get := dashboardFixture(t)
			now := time.Now().In(time.FixedZone("IST", 19800))
			day := func(month time.Month, d int) time.Time {
				return time.Date(now.Year(), month, d, 0, 0, 0, 0, now.Location())
			}
			first := day(now.Month(), 1)
			previous := first.AddDate(0, -1, 0)
			switch compare {
			case "wow":
				first = day(now.Month(), now.Day()-(int(now.Weekday())+6)%7)
				previous = first.AddDate(0, 0, -7)
			case "yoy":
				previous = first.AddDate(-1, 0, 0)
			}
			elapsed := int(day(now.Month(), now.Day()).Sub(first) / (24 * time.Hour))
			last := previous.AddDate(0, 0, elapsed)
			if compare != "wow" && last.Month() != previous.Month() {
				last = previous.AddDate(0, 1, -1)
			}
			_, err := db.ExecContext(t.Context(), `
				WITH sales AS (
					INSERT INTO events(title, event_date, venue, guest_count) VALUES
						('prior', $1::date, 'Hall', 100),
						('current', $2::date, 'Hall', 200),
						('excluded', $3::date-1, 'Hall', 300)
					RETURNING id, title
				), credits AS (
					INSERT INTO event_income(event_id, description, amount)
					SELECT id, title, CASE title WHEN 'prior' THEN 80 WHEN 'current' THEN 120 ELSE 500 END
					FROM sales
				)
				INSERT INTO event_expenses(event_id, description, amount)
				SELECT id, title, CASE title WHEN 'prior' THEN 40 WHEN 'current' THEN 150 ELSE 200 END
				FROM sales`, last.Format(time.DateOnly), now.Format(time.DateOnly), previous.Format(time.DateOnly))
			if err != nil {
				t.Fatal(err)
			}
			report := get("analytics?compare=" + compare)
			requireValues(t, report["current"].(fields), fields{
				"from": first.Format(time.DateOnly), "to": now.Format(time.DateOnly),
				"income": "120.00", "expenses": "150.00", "profit": "-30.00", "margin": "-25.00",
			})
			requireValues(t, report["previous"].(fields), fields{
				"from": previous.Format(time.DateOnly), "to": last.Format(time.DateOnly),
				"income": "80.00", "expenses": "40.00", "profit": "40.00",
			})
			requireValues(t, report["change"].(fields), fields{
				"income": "40.00", "expenses": "110.00", "profit": "-70.00",
				"income_percent": "50.00", "expenses_percent": "275.00", "profit_percent": "-175.00",
			})
			trend := report["trend"].([]any)
			if len(trend) != elapsed+1 {
				t.Fatalf("expected %d daily buckets, got %d", elapsed+1, len(trend))
			}
			requireValues(t, trend[elapsed].(fields), fields{"date": now.Format(time.DateOnly), "profit": "-30.00"})
			if elapsed > 0 {
				requireValues(t, trend[0].(fields), fields{"records": 0, "profit": "0.00"})
			}
		})
	}
}

func TestDashboardDatesAndNonPositiveBases(t *testing.T) {
	db, get := dashboardFixture(t)
	_, err := db.ExecContext(t.Context(), `
		INSERT INTO events(id,title,event_date,venue,guest_count) VALUES
			(1,'Before leap day','2023-02-28','Hall',20),
			(2,'Leap day','2024-02-29','Hall',30);
		INSERT INTO event_income(event_id,description,amount,created_at) VALUES
			(2,'Before midnight',100,'2024-03-31 18:29:59+00'),
			(2,'Midnight',0.01,'2024-03-31 18:30:00+00');
		INSERT INTO event_expenses(event_id,description,amount,expense_date,created_at) VALUES
			(1,'Old cost',15.25,NULL,'2024-03-31 18:30:00+00'),
			(2,'Backdated',30.01,'2024-02-20','2024-04-01 10:00:00+00');`)
	if err != nil {
		t.Fatal(err)
	}
	report := get("analytics?period=custom&from=2024-02-01&to=2024-02-29&compare=yoy")
	requireValues(t, report["current"].(fields), fields{"income": "100.01", "profit": "70.00"})
	requireValues(t, report["previous"].(fields), fields{"to": "2023-02-28", "income": "0.00", "profit": "-15.25", "margin": nil})
	requireValues(t, report["change"].(fields), fields{"profit": "85.25", "profit_percent": nil, "income_percent": nil})

	report = get("analytics?basis=transaction&period=custom&from=2024-04-01&to=2024-04-01")
	requireValues(t, report["current"].(fields), fields{"income": "0.01", "expenses": "15.25", "profit": "-15.24"})
	requireValues(t, report["previous"].(fields), fields{"income": "100.00", "expenses": "0.00"})
	requireValues(t, report["change"].(fields), fields{"expenses_percent": nil})
	report = get("analytics?basis=transaction&period=custom&from=2024-02-20&to=2024-02-20")
	requireValues(t, report["current"].(fields), fields{"expenses": "30.01", "margin": nil})

	all := get("analytics?period=all")
	requireValues(t, all, fields{"bucket": "month", "previous": nil, "change": nil})
	if len(all["trend"].([]any)) != 13 {
		t.Fatal("all-time trend missing intermediate months")
	}
	annual := get("analytics?period=custom&from=2020-04-01&to=2025-03-31")
	requireValues(t, annual, fields{"bucket": "year"})
	requireValues(t, annual["trend"].([]any)[3].(fields), fields{"date": "2023-01-01", "profit": "-15.25"})
}

func TestDashboardCalendarAndLabourAllocation(t *testing.T) {
	db, get := dashboardFixture(t)
	_, err := db.ExecContext(t.Context(), `
		INSERT INTO events(id,title,event_date,venue,guest_count,status) VALUES
			(1,'Lunch','2024-12-31','Room A',100,'completed'),
			(2,'Dinner','2024-12-31','Room B',80,'running'),
			(3,'Reception','2024-12-31','Room C',50,'upcoming'),
			(4,'New year','2025-01-01','Room A',60,'completed');
		INSERT INTO workers(id,name) VALUES (1,'Cook');
		INSERT INTO event_workers(id,event_id,worker_id,work_role,agreed_wage,earned_wage) VALUES
			(1,1,1,'Cook',100,110), (2,2,1,'Cook',90,NULL);
		INSERT INTO serving_groups(id,event_id,headcount,wage_per_person,actor_id,confirmed_at)
			SELECT 1,1,3,50,id,now() FROM users WHERE role='owner';
		INSERT INTO worker_payments(event_worker_id,amount,payment_date,payment_method,request_id)
			VALUES (1,15,'2024-12-31','cash',gen_random_uuid()),(1,20,'2025-01-02','upi',gen_random_uuid());
		INSERT INTO serving_payments(group_id,amount,payment_date,payment_method,request_id,recorded_by)
			SELECT 1,120,'2025-01-02','cash',gen_random_uuid(),id FROM users WHERE role='owner';`)
	if err != nil {
		t.Fatal(err)
	}
	const day = "from=2024-12-31&to=2024-12-31"
	page := get("calendar?" + day + "&offset=1&limit=1")
	requireValues(t, page, fields{
		"total": 3, "upcoming": 1, "running": 1, "completed": 1, "guests": 230,
		"unique_workers": 1, "repeat_workers": 1, "regular_assignments": 2,
		"serving_assignments": 3, "assigned": 2, "unassigned": 1,
	})
	rows := page["events"].([]any)
	markers := page["days"].([]any)
	if len(rows) != 1 || len(markers) != 1 {
		t.Fatalf("unexpected rows or markers in calendar %v", page)
	}
	requireValues(t, rows[0].(fields), fields{"title": "Dinner", "regular_assignments": 1, "serving_assignments": 0})
	requireValues(t, markers[0].(fields), fields{"date": "2024-12-31", "events": 3, "guests": 230})
	for filters, total := range map[string]int{
		"staff=repeat": 2, "staff=assigned": 2, "staff=unassigned": 1, "staff=serving": 1,
		"status=running&staff=regular": 1, "status=completed&staff=unassigned": 0,
		"q=ROOM": 3, "q=unch": 1, "future=true": 0,
	} {
		t.Run(filters, func(t *testing.T) {
			requireValues(t, get("calendar?"+day+"&"+filters), fields{"total": total})
		})
	}
	report := get("workforce?period=custom&" + day)
	requireValues(t, report, fields{
		"events": 2, "regular_assignments": 2, "serving_assignments": 3, "unique_workers": 1,
		"regular_wages": "200.00", "serving_wages": "150.00", "labour_cost": "350.00",
		"confirmed": "260.00", "estimated": "90.00", "unconfirmed": 1,
		"allocated": "155.00", "paid_in_period": "15.00", "outstanding": "105.00", "settled_percent": "59.62",
	})
	later := get("workforce?period=custom&from=2025-01-02&to=2025-01-02")
	requireValues(t, later, fields{"events": 0, "allocated": "0.00", "paid_in_period": "140.00", "outstanding": "0.00", "settled_percent": nil})
	requireValues(t, get("workforce?period=all"), fields{"from": "2024-12-31", "to": "2025-01-02", "paid_in_period": "155.00"})
	requireValues(t, get("analytics?period=custom&" + day)["current"].(fields), fields{"expenses": "350.00", "estimated": "90.00"})
	requireValues(t, get("analytics?period=custom&basis=transaction&" + day)["current"].(fields), fields{"expenses": "15.00", "estimated": "0.00"})
}

func TestDashboardUpcomingWindows(t *testing.T) {
	db, get := dashboardFixture(t)
	_, err := db.ExecContext(t.Context(), `
		INSERT INTO events(title,event_date,venue,guest_count,status)
		SELECT 'Schedule',(now() AT TIME ZONE 'Asia/Kolkata')::date+delta,'Venue',n,s
		FROM (VALUES (-1,5,'upcoming'),(0,3,'running'),(1,10,'upcoming'),(1,50,'completed'),
			(7,20,'upcoming'),(8,30,'upcoming'),(30,40,'upcoming'),(31,50,'upcoming')) a(delta,n,s)`)
	if err != nil {
		t.Fatal(err)
	}
	upcoming := get("upcoming")
	requireValues(t, upcoming["tomorrow"].(fields), fields{"events": 1, "guests": 10})
	requireValues(t, upcoming["week"].(fields), fields{"events": 2, "guests": 30})
	requireValues(t, upcoming["month"].(fields), fields{"events": 4, "guests": 100})
	days := upcoming["days"].([]any)
	if len(days) != 7 {
		t.Fatalf("got %d days", len(days))
	}
	requireValues(t, days[1].(fields), fields{"events": 0, "guests": 0})
	requireValues(t, days[6].(fields), fields{"events": 1, "guests": 20})
}

// Each ranking has a different winner. Limits apply to events, never the
// totals or the weighted average across all selected serving assignments.
func TestServingEventRankings(t *testing.T) {
	db, client := newAuthenticatedAPI(t)
	token, _ := client.login("integration_supervisor", supervisorPassword)
	_, err := db.ExecContext(t.Context(), `
		INSERT INTO events(id,title,event_date,venue,guest_count)
			SELECT i,'Dinner ' || i,date '2024-12-01'+i,'Hall',500
			FROM generate_series(1,4) i;
		INSERT INTO serving_groups(id,event_id,headcount,wage_per_person,actor_id,confirmed_at)
			SELECT g.i,g.i,g.people,g.rate,u.id,CASE WHEN g.i<>3 THEN now() END
			FROM (VALUES (1,100,10),(2,60,40),(3,1,900),(4,40,50)) g(i,people,rate)
			CROSS JOIN users u WHERE u.role='owner';
		INSERT INTO serving_payments(group_id,amount,payment_date,payment_method,request_id,recorded_by)
			SELECT 2,2150,'2025-01-01','cash',gen_random_uuid(),id FROM users WHERE role='owner';`)
	if err != nil {
		t.Fatal(err)
	}
	for sort, winner := range map[string]int{"headcount": 1, "wages": 2, "rate": 3, "outstanding": 4} {
		t.Run(sort, func(t *testing.T) {
			var report fields
			client.request("GET", "/api/v1/serving/report?period=custom&from=2024-12-01&to=2024-12-31&page_size=1&sort="+sort, token, nil, 200, &report)
			requireValues(t, report, fields{
				"events": 4, "assignments": 201, "unconfirmed": 1, "allocated": "2150.00", "paid_in_period": "0.00",
				"confirmed": "5400.00", "estimated": "900.00", "outstanding": "3250.00", "average": "31.34",
			})
			requireValues(t, report["pagination"].(fields), fields{"total": 4, "total_pages": 4})
			items := report["items"].([]any)
			if len(items) != 1 || len(report["trend"].([]any)) != 4 {
				t.Fatal("paginating the events should leave the full period trend intact")
			}
			requireValues(t, items[0].(fields), fields{"event_id": winner})
		})
	}
}
