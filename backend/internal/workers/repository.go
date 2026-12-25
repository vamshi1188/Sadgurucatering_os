package workers

import (
	"context"
	"database/sql"
	"errors"
	"strings"
)

var (
	ErrAssignmentLocked    = errors.New("cannot remove or unconfirm an assignment with confirmed wages or payments")
	ErrWorkerNotFound      = errors.New("worker not found")
	ErrEventNotFound       = errors.New("event not found")
	ErrAssignmentNotFound  = errors.New("worker assignment not found")
	ErrDuplicateAssignment = errors.New("worker is already assigned to this event")
	ErrInactiveWorker      = errors.New("worker is inactive")
	ErrInvalidInput        = errors.New("invalid worker input")
	ErrInvalidAmount       = errors.New("invalid monetary amount")
	ErrWageNotConfirmed    = errors.New("earned wage is not confirmed")
	ErrOverpayment         = errors.New("payment exceeds pending wages")
	ErrPaymentConflict     = errors.New("payment request conflict")
	ErrWageBelowPaid       = errors.New("earned wage cannot be less than amount already paid")
)

// Repository manages worker-related database operations.
type Repository struct {
	db *sql.DB
}

// NewRepository creates a worker repository.
func NewRepository(db *sql.DB) *Repository {
	return &Repository{db: db}
}

// scanner is implemented by both sql.Row and sql.Rows.
type scanner interface {
	Scan(dest ...any) error
}

// scanWorker converts a database row into a Worker.
func scanWorker(row scanner) (Worker, error) {
	var worker Worker

	err := row.Scan(
		&worker.ID,
		&worker.Name,
		&worker.Phone,
		&worker.DefaultRole, &worker.Address,
		&worker.Active,
		&worker.CreatedAt,
		&worker.UpdatedAt,
	)

	return worker, err
}

// CreateWorker registers a reusable worker profile.
func (r *Repository) CreateWorker(
	ctx context.Context,
	name string,
	phone *string,
	defaultRole *string,
	address *string,
) (Worker, error) {
	return scanWorker(r.db.QueryRowContext(
		ctx,
		`
		INSERT INTO workers (
			name,
			phone,
			default_role, address
		)
		VALUES ($1, $2, $3, $4)
		RETURNING
			id,
			name,
			phone,
			default_role, address,
			active,
			created_at,
			updated_at
		`,
		name,
		phone,
		defaultRole, address,
	))
}

// ListWorkers returns worker profiles with optional
// search and active-status filtering.
func (r *Repository) ListWorkers(
	ctx context.Context,
	search string,
	activeOnly bool,
) ([]Worker, error) {
	search = strings.TrimSpace(search)

	rows, err := r.db.QueryContext(
		ctx,
		`
		SELECT
			id,
			name,
			phone,
			default_role, address,
			active,
			created_at,
			updated_at
		FROM workers
		WHERE
			($1 = '' OR
			 STRPOS(LOWER(name), LOWER($1)) > 0 OR
			 STRPOS(COALESCE(phone, ''), $1) > 0 OR
			 STRPOS(
				LOWER(COALESCE(default_role, '')),
				LOWER($1)
			 ) > 0)
			AND ($2 = FALSE OR active = TRUE)
		ORDER BY LOWER(name) ASC, id ASC
		`,
		search,
		activeOnly,
	)

	if err != nil {
		return nil, err
	}
	defer rows.Close()

	workers := make([]Worker, 0)

	for rows.Next() {
		worker, err := scanWorker(rows)
		if err != nil {
			return nil, err
		}

		workers = append(workers, worker)
	}

	if err := rows.Err(); err != nil {
		return nil, err
	}

	return workers, nil
}

// GetWorkerByID retrieves a single worker profile.
func (r *Repository) GetWorkerByID(
	ctx context.Context,
	id int64,
) (Worker, error) {
	worker, err := scanWorker(r.db.QueryRowContext(
		ctx,
		`
		SELECT
			id,
			name,
			phone,
			default_role, address,
			active,
			created_at,
			updated_at
		FROM workers
		WHERE id = $1
		`,
		id,
	))

	if errors.Is(err, sql.ErrNoRows) {
		return Worker{}, ErrWorkerNotFound
	}

	return worker, err
}

// UpdateWorker updates the complete worker profile.
func (r *Repository) UpdateWorker(
	ctx context.Context,
	id int64,
	name string,
	phone *string,
	defaultRole *string,
	active bool,
	address *string,
	setAddress bool,
) (Worker, error) {
	worker, err := scanWorker(r.db.QueryRowContext(
		ctx,
		`
		UPDATE workers
		SET
			name = $2,
			phone = $3,
			default_role = $4,
			active = $5,
            address = CASE WHEN $7 THEN $6 ELSE address END,
			updated_at = NOW()
		WHERE id = $1
		RETURNING
			id,
			name,
			phone,
			default_role, address,
			active,
			created_at,
			updated_at
		`,
		id,
		name,
		phone,
		defaultRole,
		active, address, setAddress,
	))

	if errors.Is(err, sql.ErrNoRows) {
		return Worker{}, ErrWorkerNotFound
	}

	return worker, err
}

// SetWorkerActive activates or deactivates a worker
// without deleting their historical records.
func (r *Repository) SetWorkerActive(
	ctx context.Context,
	id int64,
	active bool,
) (Worker, error) {
	worker, err := scanWorker(r.db.QueryRowContext(
		ctx,
		`
		UPDATE workers
		SET
			active = $2,
			updated_at = NOW()
		WHERE id = $1
		RETURNING
			id,
			name,
			phone,
			default_role, address,
			active,
			created_at,
			updated_at
		`,
		id,
		active,
	))

	if errors.Is(err, sql.ErrNoRows) {
		return Worker{}, ErrWorkerNotFound
	}

	return worker, err
}
