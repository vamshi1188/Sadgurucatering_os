package owners

import (
	"context"
	"crypto/sha256"
	"database/sql"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/auth"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/finance"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/migrations"
)

func TestValidation(t *testing.T) {
	for _, s := range []string{"0.01", "120", "9999999999.99"} {
		if !validAmount(s) {
			t.Error(s)
		}
	}
	for _, s := range []string{"", "0", "0.00", "-0.10", "0.0001", "0.010", "NaN", "1e2", "10000000000"} {
		if validAmount(s) {
			t.Error(s)
		}
	}
	if validDate("2025-02-29") || !validDate("2024-02-29") || validPayer("business") {
		t.Error("invalid date or payer")
	}
}

func setup(t *testing.T) *sql.DB {
	raw := os.Getenv("WORKERS_TEST_DATABASE_URL")
	if raw == "" {
		t.Skip("WORKERS_TEST_DATABASE_URL is not configured")
	}
	u, err := url.Parse(raw)
	if err != nil || u.Path != "/sadguru_workers_test" {
		t.Fatal("requires isolated worker test database")
	}
	base, err := sql.Open("postgres", raw)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { base.Close() })
	var name string
	if err = base.QueryRow("select current_database()").Scan(&name); err != nil || name != "sadguru_workers_test" {
		t.Fatal("unexpected database")
	}
	schema := fmt.Sprintf("owner_test_%d", time.Now().UnixNano())
	if _, err = base.Exec("CREATE SCHEMA " + schema); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		if _, err := base.Exec("DROP SCHEMA " + schema + " CASCADE"); err != nil {
			t.Error(err)
		}
	})
	q := u.Query()
	q.Set("search_path", schema)
	u.RawQuery = q.Encode()
	p, err := filepath.Abs("../../../migrations")
	if err != nil {
		t.Fatal(err)
	}
	if err = migrations.Up(u.String(), p); err != nil {
		t.Fatal(err)
	}
	db, err := sql.Open("postgres", u.String())
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { db.Close() })
	return db
}
func TestOwnerLedger(t *testing.T) {
	db := setup(t)
	exec := func(s string, args ...any) {
		t.Helper()
		if _, err := db.Exec(s, args...); err != nil {
			t.Fatal(err)
		}
	}
	exec(`
    INSERT INTO users(username,password_hash,role) VALUES('o','test','owner'),('s','test','supervisor');
    INSERT INTO events(title,event_date,venue,guest_count) VALUES('Test','2025-11-18','Hall',50);
    INSERT INTO event_income(event_id,description,amount) VALUES(1,'Receipt',80000);
    INSERT INTO workers(name) VALUES ('Cook');
    INSERT INTO event_workers(event_id,worker_id,work_role,agreed_wage,earned_wage)
        VALUES (1,1,'Cook',5000,5000);
    INSERT INTO serving_groups(event_id,headcount,wage_per_person,confirmed_at,actor_id)
        VALUES(1,9,800,now(),1)`)
	for id, role := range []string{"owner", "supervisor"} {
		hash := sha256.Sum256([]byte(role))
		exec("INSERT INTO auth_sessions(user_id,token_hash,expires_at) VALUES ($1,$2,now()+interval '1 day')", id+1, hash[:])
	}
	mux := http.NewServeMux()
	Register(mux, db)
	server := auth.New(auth.NewRepository(db)).RequireOwner(mux)
	call := func(role, path, body string) *httptest.ResponseRecorder {
		method := "POST"
		if body == "" {
			method = "GET"
		}
		req := httptest.NewRequest(method, "/api/v1/owners/"+path, strings.NewReader(body))
		req.Header.Set("Authorization", "Bearer "+role)
		rec := httptest.NewRecorder()
		server.ServeHTTP(rec, req)
		return rec
	}
	check := func(path, body string, want int) map[string]any {
		t.Helper()
		rec := call("owner", path, body)
		if rec.Code != want {
			t.Fatalf("%s got %d want %d %s", path, rec.Code, want, rec.Body)
		}
		var out struct {
			Data map[string]any `json:"data"`
		}
		if err := json.Unmarshal(rec.Body.Bytes(), &out); err != nil {
			t.Fatal(err)
		}
		return out.Data
	}
	for _, path := range []string{"statement", "classify", "expenses", "settlements", "reversals"} {
		body := "{}"
		if path == "statement" {
			body = ""
		}
		if call("supervisor", path, body).Code != 403 {
			t.Fatal("supervisor authorized")
		}
	}
	for _, q := range []string{"offset=-1", "payer=other", "from=2024-12-01", "event_id=0", "mode=unknown"} {
		check("statement?"+q, "", 400)
	}
	summary := func(filter string, fields map[string]string) {
		t.Helper()
		data := check("statement?"+filter, "", 200)
		s := data["summary"].(map[string]any)
		for k, v := range fields {
			if s[k] != v {
				t.Fatalf("%s expected %s=%s got %v", filter, k, v, s)
			}
		}
	}
	expense := `{"event_id":1,"description":"Catering","amount":"10000","payer":"me","expense_date":"2025-11-18","payment_method":"cash","request_id":"00000000-0000-4000-8000-000000000001"}`
	check("expenses", strings.Replace(expense, "me\"", "business\"", 1), 400)
	check("expenses", expense, 201)
	check("expenses", expense, 201)
	check("expenses", strings.Replace(expense, "10000", "100", 1), 409)
	check("expenses", strings.NewReplacer("10000", "15000", "me\"", "dad\"", "000001\"", "000002\"").Replace(expense), 201)
	summary("event_id=1", map[string]string{"spent": "25000.00", "workforce": "0.00", "unclassified": "0.00"})
	exec(`INSERT INTO serving_payments(group_id,amount,payment_date,payment_method,request_id,payer,recorded_by)
      VALUES(1,3200,'2025-11-18','upi','00000000-0000-4000-8000-000000000003','me',1)`)
	profit := func() {
		f, err := finance.NewRepository(db).GetFinancials(context.Background(), 1)
		if err != nil || f.Profit != "42800.00" || f.TotalExpenses != "37200.00" || len(f.Expenses) != 4 {
			t.Fatalf("%+v %v", f, err)
		}
	}
	profit()
	summary("payer=me", map[string]string{"current": "13200.00"})
	summary("payer=dad", map[string]string{"current": "15000.00"})
	summary("event_id=1&mode=claims", map[string]string{"current": "28200.00", "manual": "25000.00", "workforce": "3200.00"})
	payment := `{"payer":"me","payment_date":"2025-12-01","payment_method":"upi","request_id":"00000000-0000-4000-8000-000000000004","allocations":[{"claim_id":1,"amount":"4999.99"},{"claim_id":3,"amount":"0.01"}]}`
	check("settlements", payment+"{}", 400)
	check("settlements", strings.Replace(payment, "12-01", "11-01", 1), 409)
	check("settlements", strings.Replace(payment, "id\":3", "id\":2", 1), 409)
	id := check("settlements", payment, 201)["settlement_id"]
	if check("settlements", payment, 201)["settlement_id"] != id {
		t.Error("replay changed receipt")
	}
	check("settlements", strings.Replace(payment, "4999.99", "1", 1), 409)
	summary("payer=me&mode=pending", map[string]string{"current": "8200.00", "received": "5000.00"})
	history := check("statement?mode=history", "", 200)["page"].(map[string]any)["rows"].([]any)
	if len(history) != 2 || history[0].(map[string]any)["settlement_total"] != "5000.00" {
		t.Fatalf("unexpected history %+v", history)
	}
	summary("mode=events", map[string]string{"current": "23200.00"})
	summary("from=2025-11-01&to=2025-11-30", map[string]string{"opening": "0.00", "closing": "28200.00", "current": "23200.00"})
	summary("from=2025-12-01&to=2025-12-31", map[string]string{"opening": "28200.00", "spent": "0.00", "received": "5000.00", "closing": "23200.00"})
	profit()
	for _, s := range []string{"DELETE FROM events WHERE id=1", "DELETE FROM event_expenses WHERE id=1", "DELETE FROM owner_allocations", "UPDATE owner_settlements SET payer='dad'"} {
		if _, err := db.Exec(s); err == nil {
			t.Fatal("allowed destructive change", s)
		}
	}
	result := make(chan int, 2)
	for i := 5; i <= 6; i++ {
		go func() {
			result <- call("owner", "settlements", strings.NewReplacer("000004\"", fmt.Sprintf("00000%d\"", i), "4999.99", "5000.01", "0.01\"}]", "3199.99\"}]").Replace(payment)).Code
		}()
	}
	a, b := <-result, <-result
	if (a != 201 || b != 409) && (a != 409 || b != 201) {
		t.Fatalf("concurrent reimbursement statuses %d %d", a, b)
	}
	summary("payer=me", map[string]string{"current": "0.00"})
	reverse := fmt.Sprintf(`{"settlement_id":%v,"payment_date":"2026-01-05","reason":"Incorrect entry","request_id":"00000000-0000-4000-8000-000000000007"}`, id)
	check("reversals", reverse, 201)
	check("reversals", reverse, 201)
	check("reversals", strings.Replace(reverse, "000007", "000008", 1), 409)
	summary("payer=me&from=2026-01-01&to=2026-01-31", map[string]string{"opening": "0.00", "received": "-5000.00", "closing": "5000.00"})
	profit()
	exec(`INSERT INTO worker_payments(event_worker_id,amount,payment_date,payment_method,request_id,payer,actor_id)
        VALUES(1,5000,'2026-01-10','cash','00000000-0000-4000-8000-000000000009','dad',1);
        INSERT INTO event_expenses(event_id,description,amount) VALUES(1,'Legacy',123)`)
	summary("event_id=1", map[string]string{"current": "25000.00", "unclassified": "123.00", "total_manual": "25123.00"})
	check("classify", `{"event_id":1,"expense_id":3,"payer":"dad"}`, 201)
	check("classify", `{"event_id":1,"expense_id":3,"payer":"me"}`, 404)
	summary("payer=dad", map[string]string{"current": "20123.00"})
}
