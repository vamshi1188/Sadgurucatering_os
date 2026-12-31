package migrations

import (
	"database/sql"
	"fmt"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/golang-migrate/migrate/v4"
	_ "github.com/lib/pq"
)

// Exercise real incremental migrations and the rollback guards in a private
// schema. Never run a down migration or force a version on an application DB.
func TestWorkforceUpgrade(t *testing.T) {
	raw := os.Getenv("WORKERS_TEST_DATABASE_URL")
	if raw == "" {
		t.Skip("WORKERS_TEST_DATABASE_URL is not configured")
	}
	u, err := url.Parse(raw)
	if err != nil || u.Path != "/sadguru_workers_test" || (u.Hostname() != "127.0.0.1" && !strings.HasPrefix(u.Query().Get("host"), "/")) {
		t.Fatal("requires an isolated local worker test database")
	}
	base, err := sql.Open("postgres", raw)
	if err != nil {
		t.Fatal(err)
	}
	defer base.Close()
	var name string
	if err = base.QueryRow("SELECT current_database()").Scan(&name); err != nil || name != "sadguru_workers_test" {
		t.Fatal("unexpected database")
	}

	schema := fmt.Sprintf("upgrade_test_%d", time.Now().UnixNano())
	if _, err = base.Exec("CREATE SCHEMA " + schema); err != nil {
		t.Fatal(err)
	}
	defer func() {
		if _, err := base.Exec("DROP SCHEMA " + schema + " CASCADE"); err != nil {
			t.Error(err)
		}
	}()
	query := u.Query()
	query.Set("search_path", schema)
	u.RawQuery = query.Encode()
	db, err := sql.Open("postgres", u.String())
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()

	dir, err := filepath.Abs("../../migrations")
	if err != nil {
		t.Fatal(err)
	}
	latest, err := Latest(dir)
	if err != nil {
		t.Fatal(err)
	}
	source := (&url.URL{Scheme: "file", Path: dir}).String()
	m, err := migrate.New(source, u.String())
	if err != nil {
		t.Fatal(err)
	}
	defer m.Close()
	checkVersion := func(want int) {
		t.Helper()
		var version int
		var dirty bool
		err := db.QueryRow("SELECT version,dirty FROM schema_migrations").Scan(&version, &dirty)
		if err != nil || version != want || dirty {
			t.Fatalf("expected clean %d, got %d dirty=%t err=%v", want, version, dirty, err)
		}
	}
	advance := func(want int) {
		t.Helper()
		if err := m.Migrate(uint(want)); err != nil {
			t.Fatal(err)
		}
		checkVersion(want)
	}
	exec := func(query string) {
		t.Helper()
		if _, err := db.Exec(query); err != nil {
			t.Fatal(err)
		}
	}
	advance(8)
	exec(`
		INSERT INTO users(username,password_hash,role) VALUES ('fixture_owner','unusable','owner');
		INSERT INTO events(title,event_date,venue,guest_count,status)
		    VALUES ('Harvest lunch','2025-03-31','Assembly hall',275,'completed');
		INSERT INTO event_income(event_id,description,amount) VALUES (1,'Recorded income',80000);
		INSERT INTO event_expenses(event_id,description,amount,created_at)
		    VALUES (1,'Produce',18000.25,'2025-03-31T18:31:00Z');
		INSERT INTO workers(name) VALUES ('Chef'),('Helper');
		INSERT INTO event_workers(event_id,worker_id,work_role,agreed_wage,earned_wage)
		    VALUES (1,1,'Cooking',5000,4900.50),(1,2,'Preparation',800,NULL);
		INSERT INTO worker_payments(event_worker_id,amount,payment_date,payment_method,request_id,recorded_by)
		    VALUES (1,3050.25,'2025-04-01','cash','21000000-0000-4000-8000-000000000001',1);`)
	advance(9)
	exec(`UPDATE workers SET address='Historical address' WHERE id=1;
	      UPDATE event_workers SET removed_at=now() WHERE worker_id=2;`)
	checkCosts := func() {
		t.Helper()
		var count int
		var total string
		err := db.QueryRow("SELECT count(*),sum(amount)::text FROM event_expenses_with_wages").Scan(&count, &total)
		if err != nil || count != 2 || total != "22900.75" {
			t.Fatalf("expected two costs totalling 22900.75, got %d %s (%v)", count, total, err)
		}
	}
	checkCosts()
	advance(11)
	checkCosts()
	verifyHistory := func() {
		t.Helper()
		var ok bool
		err := db.QueryRow(`SELECT
			EXISTS (SELECT FROM workers WHERE id=1 AND address='Historical address')
			AND EXISTS (SELECT FROM event_workers WHERE worker_id=2 AND removed_at IS NOT NULL)
			AND EXISTS (SELECT FROM event_income WHERE event_id=1 AND amount=80000)
			AND EXISTS (SELECT FROM worker_payments WHERE id=1 AND payer IS NULL
			    AND recorded_by=1 AND actor_id=1 AND amount=3050.25 AND payment_date='2025-04-01')
			AND EXISTS (SELECT FROM event_expenses WHERE id=1 AND description='Produce' AND amount=18000.25
			    AND created_at='2025-03-31T18:31:00Z' AND expense_date IS NULL AND payer IS NULL)
			AND NOT EXISTS (SELECT FROM owner_claims)`).Scan(&ok)
		if err != nil || !ok {
			t.Fatalf("legacy history changed or claim fabricated: %v", err)
		}
	}
	verifyHistory()

	// Intentional failures run directly in transactions. Running a failing
	// migration through migrate would mark this otherwise clean schema dirty.
	refuse := func(script, fixture, reason string) {
		t.Helper()
		sqlBytes, err := os.ReadFile(filepath.Join(dir, script))
		if err != nil {
			t.Fatal(err)
		}
		tx, err := db.Begin()
		if err != nil {
			t.Fatal(err)
		}
		defer tx.Rollback()
		if _, err = tx.Exec(fixture); err != nil {
			t.Fatal(err)
		}
		if _, err = tx.Exec(string(sqlBytes)); err == nil || !strings.Contains(err.Error(), reason) {
			t.Fatalf("missing rollback protection for %s: %v", script, err)
		}
	}
	refuse("000011_owner_settlements.down.sql",
		"UPDATE event_expenses SET payer='dad',classified_by=1,classified_at=now() WHERE id=1",
		"owner financial history exists")
	if err = m.Steps(-1); err != nil {
		t.Fatal(err)
	}
	checkVersion(10)
	refuse("000010_serving_staff.down.sql",
		"INSERT INTO serving_groups(event_id,headcount,wage_per_person,actor_id) VALUES (1,9,800,1)",
		"Cannot remove serving or payment audit history")
	if err = m.Steps(-1); err != nil {
		t.Fatal(err)
	}
	checkVersion(9)
	checkCosts()
	for range 2 {
		if err = Up(u.String(), dir); err != nil {
			t.Fatal(err)
		}
		checkVersion(latest)
		verifyHistory()
		checkCosts()
	}
	var protected int
	if err := db.QueryRow(`SELECT count(*) FROM pg_constraint WHERE confrelid='events'::regclass AND confdeltype='r' AND convalidated`).Scan(&protected); err != nil || protected != 5 {
		t.Fatalf("expected all five event references to restrict deletion: %d, %v", protected, err)
	}
	refuse("000013_protect_event_finance.down.sql", "SELECT 1", "Cannot restore cascading deletion")
	refuse("000012_income_requests.down.sql",
		"INSERT INTO income_requests(request_id,fingerprint,income_id) VALUES ('21000000-0000-4000-8000-000000000002',decode(repeat('ab',32),'hex'),1)",
		"income retry history exists")
}
