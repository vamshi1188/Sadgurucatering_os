package finance

import (
	"context"
	"crypto/sha256"
	"database/sql"
	"encoding/json"
	"errors"
	"regexp"
	"strings"
)

var ErrIncomeRequestConflict = errors.New("income request already used for different or deleted income")
var incomeRequestPattern = regexp.MustCompile(`^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$`)

// Canonicalize validated decimal strings without converting money to float.
func canonicalIncomeAmount(amount string) string {
	whole, frac, _ := strings.Cut(amount, ".")
	whole = strings.TrimLeft(whole, "0")
	if whole == "" {
		whole = "0"
	}
	return whole + "." + (frac + "00")[:2]
}

// AddIncomeOnce is additive: legacy clients continue to use AddIncome.
// The authenticated actor is part of the request identity.
func (s *Service) AddIncomeOnce(ctx context.Context, actor, eventID int64, description, amount, requestID string) (Entry, error) {
	description, amount = strings.TrimSpace(description), strings.TrimSpace(amount)
	if actor <= 0 || eventID <= 0 || !incomeRequestPattern.MatchString(requestID) || requestID == "00000000-0000-0000-0000-000000000000" {
		return Entry{}, ErrInvalidInput
	}
	if err := s.repository.Validate(description, amount); err != nil {
		return Entry{}, err
	}
	amount = canonicalIncomeAmount(amount)
	canonical, err := json.Marshal([]any{actor, eventID, description, amount})
	if err != nil {
		return Entry{}, err
	}
	fp := sha256.Sum256(canonical)
	return s.repository.addIncomeOnce(ctx, eventID, description, amount, requestID, fp[:])
}

func (r *Repository) addIncomeOnce(ctx context.Context, eventID int64, description, amount, requestID string, fingerprint []byte) (Entry, error) {
	// At READ COMMITTED, the next statement sees the winner of an insert
	// conflict even when that transaction committed while this one waited.
	tx, err := r.db.BeginTx(ctx, &sql.TxOptions{Isolation: sql.LevelReadCommitted})
	if err != nil {
		return Entry{}, err
	}
	defer tx.Rollback()
	result, err := tx.ExecContext(ctx, `INSERT INTO income_requests(request_id,fingerprint)
        VALUES ($1,$2) ON CONFLICT(request_id) DO NOTHING`, requestID, fingerprint)
	if err != nil {
		return Entry{}, err
	}
	n, err := result.RowsAffected()
	if err != nil {
		return Entry{}, err
	}
	var entry Entry
	if n == 0 {
		err = tx.QueryRowContext(ctx, `SELECT i.id,i.event_id,i.description,i.amount::text,i.created_at::text
            FROM income_requests r JOIN event_income i ON i.id=r.income_id
            WHERE r.request_id=$1 AND r.fingerprint=$2`, requestID, fingerprint).Scan(
			&entry.ID, &entry.EventID, &entry.Description, &entry.Amount, &entry.CreatedAt)
		if errors.Is(err, sql.ErrNoRows) {
			return Entry{}, ErrIncomeRequestConflict
		}
		if err != nil {
			return Entry{}, err
		}
		return entry, tx.Commit()
	}
	err = tx.QueryRowContext(ctx, `INSERT INTO event_income(event_id,description,amount)
        SELECT id,$2,$3::numeric FROM events WHERE id=$1
        RETURNING id,event_id,description,amount::text,created_at::text`, eventID, description, amount).Scan(
		&entry.ID, &entry.EventID, &entry.Description, &entry.Amount, &entry.CreatedAt)
	if errors.Is(err, sql.ErrNoRows) {
		return Entry{}, ErrNotFound
	}
	if err != nil {
		return Entry{}, err
	}
	if _, err = tx.ExecContext(ctx, `UPDATE income_requests SET income_id=$2 WHERE request_id=$1`, requestID, entry.ID); err != nil {
		return Entry{}, err
	}
	return entry, tx.Commit()
}
