package owners

import (
	"context"
	"database/sql"
	"encoding/json"
	"net/http"
	"slices"
	"strings"

	"github.com/lib/pq"
	"github.com/vamshi1188/Sadgurucatering_os/backend/internal/finance"
)

type payment struct {
	Payer     string `json:"payer"`
	Method    string `json:"payment_method"`
	Reference string `json:"payment_reference"`
	RequestID string `json:"request_id"`
}

func (p payment) valid() bool {
	return validPayer(p.Payer) && validMethod(p.Method) && validText(p.Reference, 150)
}

func (h handler) expense(r *http.Request, actor int64) (any, error) {
	var in struct {
		payment
		Event       int64  `json:"event_id"`
		Description string `json:"description"`
		Amount      string `json:"amount"`
		Date        string `json:"expense_date"`
	}
	if !decode(r, &in) || !in.valid() || in.Event < 1 || !validDate(in.Date) || !validAmount(in.Amount) ||
		strings.TrimSpace(in.Description) == "" || !validText(in.Description, 255) {
		return nil, invalid
	}
	ctx := r.Context()
	return h.record(ctx, actor, "expense", in.RequestID, in, func(tx *sql.Tx) (any, error) {
		var e finance.Entry
		err := tx.QueryRowContext(ctx, `
            INSERT INTO event_expenses(event_id,description,amount,expense_date,payer,
                recorded_by,classified_by,classified_at,payment_method,payment_reference,request_id)
            SELECT id,$2,$3,$4,$5,$6,$6,now(),$7,$8,$9 FROM events WHERE id=$1
            RETURNING id,event_id,description,amount::text,created_at::text`,
			in.Event, strings.TrimSpace(in.Description), in.Amount, in.Date, in.Payer, actor, in.Method, in.Reference, in.RequestID).
			Scan(&e.ID, &e.EventID, &e.Description, &e.Amount, &e.CreatedAt)
		return e, err
	})
}

func (h handler) classify(r *http.Request, actor int64) (any, error) {
	var in struct {
		Event   int64  `json:"event_id"`
		Expense int64  `json:"expense_id"`
		Payer   string `json:"payer"`
	}
	if !decode(r, &in) || !validPayer(in.Payer) || in.Event < 1 || in.Expense < 1 {
		return nil, invalid
	}
	// A conditional update serializes with deletion and competing classification.
	var id int64
	err := h.db.QueryRowContext(r.Context(), `UPDATE event_expenses
        SET payer=$3,classified_by=$4,classified_at=now()
        WHERE id=$1 AND event_id=$2 AND payer IS NULL RETURNING id`,
		in.Expense, in.Event, in.Payer, actor).Scan(&id)
	return map[string]int64{"expense_id": id}, err
}

type allocation struct {
	Claim  int64  `json:"claim_id"`
	Amount string `json:"amount"`
}

func (h handler) settle(r *http.Request, actor int64) (any, error) {
	var in struct {
		payment
		Date        string       `json:"payment_date"`
		Allocations []allocation `json:"allocations"`
	}
	if !decode(r, &in) || !in.valid() || !validDate(in.Date) || len(in.Allocations) == 0 || len(in.Allocations) > 1000 {
		return nil, invalid
	}
	ids := make([]int64, len(in.Allocations))
	seen := map[int64]bool{}
	for i, a := range in.Allocations {
		if a.Claim < 1 || seen[a.Claim] || !validAmount(a.Amount) {
			return nil, invalid
		}
		ids[i], seen[a.Claim] = a.Claim, true
	}
	slices.SortFunc(in.Allocations, func(a, b allocation) int { return int(a.Claim - b.Claim) })
	ctx := r.Context()
	return h.record(ctx, actor, "settle", in.RequestID, in, func(tx *sql.Tx) (any, error) {
		if err := lockClaims(ctx, tx, ids, in.Payer); err != nil {
			return nil, err
		}
		var id int64
		err := tx.QueryRowContext(ctx, `INSERT INTO owner_settlements(payer,payment_date,payment_method,payment_reference,request_id,recorded_by)
            VALUES($1,$2,$3,$4,$5,$6) RETURNING id`, in.Payer, in.Date, in.Method, in.Reference, in.RequestID, actor).Scan(&id)
		if err != nil {
			return nil, err
		}
		rows, err := json.Marshal(in.Allocations)
		if err != nil {
			return nil, err
		}
		_, err = tx.ExecContext(ctx, `INSERT INTO owner_allocations(settlement_id,payer,claim_id,amount)
            SELECT $1,$2,claim_id,amount FROM jsonb_to_recordset($3::jsonb) AS a(claim_id bigint,amount numeric)`, id, in.Payer, string(rows))
		return map[string]int64{"settlement_id": id}, err
	})
}

func lockClaims(ctx context.Context, tx *sql.Tx, ids []int64, payer string) error {
	var n int
	if err := tx.QueryRowContext(ctx, `SELECT count(*) FROM (
        SELECT id FROM owner_claims WHERE id=ANY($1) AND payer=$2 ORDER BY id FOR UPDATE
    ) locked`, pq.Array(ids), payer).Scan(&n); err != nil {
		return err
	}
	if n == 0 || n != len(ids) {
		return conflict
	}
	return nil
}

func (h handler) reverse(r *http.Request, actor int64) (any, error) {
	var in struct {
		ID        int64  `json:"settlement_id"`
		Date      string `json:"payment_date"`
		Reason    string `json:"reason"`
		RequestID string `json:"request_id"`
	}
	if !decode(r, &in) || in.ID < 1 || !validDate(in.Date) || !validText(in.Reason, 255) || strings.TrimSpace(in.Reason) == "" {
		return nil, invalid
	}
	ctx := r.Context()
	return h.record(ctx, actor, "reverse", in.RequestID, in, func(tx *sql.Tx) (any, error) {
		var ids pq.Int64Array
		var payer string
		err := tx.QueryRowContext(ctx, `SELECT payer, array(SELECT claim_id FROM owner_allocations WHERE settlement_id=$1)
            FROM owner_settlements WHERE id=$1 FOR UPDATE`, in.ID).Scan(&payer, &ids)
		if err != nil {
			return nil, err
		}
		if err = lockClaims(ctx, tx, ids, payer); err != nil {
			return nil, err
		}
		_, err = tx.ExecContext(ctx, `INSERT INTO owner_reversals(settlement_id,payment_date,reason,request_id,recorded_by)
            VALUES($1,$2,$3,$4,$5)`, in.ID, in.Date, in.Reason, in.RequestID, actor)
		return map[string]int64{"settlement_id": in.ID}, err
	})
}
