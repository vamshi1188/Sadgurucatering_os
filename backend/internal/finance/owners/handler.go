// Package owners records personally funded expenses, actual wage payments,
// and reimbursement allocations without changing event costs on settlement.
package owners

import (
	"context"
	"crypto/sha256"
	"database/sql"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"regexp"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/lib/pq"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/auth"
	api "github.com/vamshi1188/Sadgurucatering_os/backend/internal/errors"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/response"
)

var (
	amountPattern = regexp.MustCompile(`^[0-9]{1,10}(\.[0-9]{1,2})?$`)
	uuidPattern   = regexp.MustCompile(`^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$`)
	invalid       = api.InvalidRequest("Invalid owner transaction")
	conflict      = api.ConflictError("Record changed or ineligible. Refresh before continuing.")
	missing       = api.NotFoundError("Record not found")
)

func validAmount(s string) bool { return amountPattern.MatchString(s) && strings.Trim(s, "0.") != "" }
func validPayer(s string) bool  { return s == "me" || s == "dad" }
func validText(s string, n int) bool {
	return !strings.ContainsRune(s, 0) && utf8.RuneCountInString(s) <= n
}
func validMethod(s string) bool {
	return s == "cash" || s == "upi" || s == "bank_transfer" || s == "other"
}
func validDate(s string) bool {
	_, err := time.Parse(time.DateOnly, s)
	return err == nil && s >= "1900-01-01" && s <= time.Now().UTC().Add(330*time.Minute).Format(time.DateOnly)
}

type handler struct{ db *sql.DB }
type action func(*http.Request, int64) (any, error)

func Register(mux *http.ServeMux, db *sql.DB) {
	h := handler{db}
	for pattern, op := range map[string]action{
		"GET /api/v1/owners/statement":    h.statement,
		"POST /api/v1/owners/expenses":    h.expense,
		"POST /api/v1/owners/classify":    h.classify,
		"POST /api/v1/owners/settlements": h.settle,
		"POST /api/v1/owners/reversals":   h.reverse,
	} {
		mux.HandleFunc(pattern, func(w http.ResponseWriter, r *http.Request) {
			w.Header().Set("Cache-Control", "no-store")
			actor, role := auth.CurrentUserIdentity(r)
			if actor <= 0 || role != "owner" {
				response.WriteError(w, api.ForbiddenError("Owner permission required"))
				return
			}
			r.Body = http.MaxBytesReader(w, r.Body, 128<<10)
			data, err := op(r, actor)
			if err != nil {
				var pg *pq.Error
				switch {
				case errors.Is(err, sql.ErrNoRows):
					err = missing
				case errors.As(err, &pg) && pg.Code.Class() == "23":
					err = conflict
				}
				response.WriteError(w, err)
				return
			}
			status := http.StatusOK
			if r.Method == http.MethodPost {
				status = http.StatusCreated
			}
			response.Write(w, status, data, "")
		})
	}
}

func decode(r *http.Request, v any) bool {
	d := json.NewDecoder(r.Body)
	d.DisallowUnknownFields()
	return d.Decode(v) == nil && d.Decode(new(any)) == io.EOF
}

// A duplicate request waits on the unique key, then reads the original result.
// Checking the actor, operation and canonical body prevents conflicting reuse.
func (h handler) record(ctx context.Context, actor int64, op, id string, body any, write func(*sql.Tx) (any, error)) (any, error) {
	if !uuidPattern.MatchString(id) || id == "00000000-0000-0000-0000-000000000000" {
		return nil, invalid
	}
	canonical, err := json.Marshal([]any{actor, op, body})
	if err != nil {
		return nil, err
	}
	fp := sha256.Sum256(canonical)
	tx, err := h.db.BeginTx(ctx, nil)
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	result, err := tx.ExecContext(ctx, `INSERT INTO owner_requests(request_id,fingerprint) VALUES($1,$2)
        ON CONFLICT(request_id) DO NOTHING`, id, fp[:])
	if err != nil {
		return nil, err
	}
	n, err := result.RowsAffected()
	if err != nil {
		return nil, err
	}
	if n == 0 {
		var saved json.RawMessage
		err = tx.QueryRowContext(ctx, `SELECT response FROM owner_requests WHERE request_id=$1 AND fingerprint=$2`, id, fp[:]).Scan(&saved)
		if errors.Is(err, sql.ErrNoRows) {
			return nil, conflict
		}
		return saved, err
	}
	data, err := write(tx)
	if err != nil {
		return nil, err
	}
	raw, err := json.Marshal(data)
	if err != nil {
		return nil, err
	}
	if _, err = tx.ExecContext(ctx, `UPDATE owner_requests SET response=$2::jsonb WHERE request_id=$1`, id, string(raw)); err != nil {
		return nil, err
	}
	return data, tx.Commit()
}
