package events

import (
	"context"
	"database/sql"
	"errors"
)

var ErrNotFound = errors.New("event not found")

type Repository struct {
	db *sql.DB
}

func NewRepository(db *sql.DB) *Repository {
	return &Repository{db: db}
}

func (r *Repository) Create(
	ctx context.Context,
	title string,
	eventDate string,
	venue string,
	guestCount int,
	status Status,
) (Event, error) {
	var event Event

	err := r.db.QueryRowContext(
		ctx,
		`
		INSERT INTO events (
			title,
			event_date,
			venue,
			guest_count,
			status
		)
		VALUES ($1, $2, $3, $4, $5)
		RETURNING
			id,
			title,
			event_date::text,
			venue,
			guest_count,
			status,
			created_at,
			updated_at
		`,
		title,
		eventDate,
		venue,
		guestCount,
		status,
	).Scan(
		&event.ID,
		&event.Title,
		&event.EventDate,
		&event.Venue,
		&event.GuestCount,
		&event.Status,
		&event.CreatedAt,
		&event.UpdatedAt,
	)

	return event, err
}

func (r *Repository) List(ctx context.Context) ([]Event, error) {
	rows, err := r.db.QueryContext(
		ctx,
		`
		SELECT
			id,
			title,
			event_date::text,
			venue,
			guest_count,
			status,
			created_at,
			updated_at
		FROM events
		ORDER BY event_date ASC, id ASC
		`,
	)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	events := make([]Event, 0)

	for rows.Next() {
		var event Event

		if err := rows.Scan(
			&event.ID,
			&event.Title,
			&event.EventDate,
			&event.Venue,
			&event.GuestCount,
			&event.Status,
			&event.CreatedAt,
			&event.UpdatedAt,
		); err != nil {
			return nil, err
		}

		events = append(events, event)
	}

	if err := rows.Err(); err != nil {
		return nil, err
	}

	return events, nil
}

func (r *Repository) GetByID(
	ctx context.Context,
	id int64,
) (Event, error) {
	var event Event

	err := r.db.QueryRowContext(
		ctx,
		`
		SELECT
			id,
			title,
			event_date::text,
			venue,
			guest_count,
			status,
			created_at,
			updated_at
		FROM events
		WHERE id = $1
		`,
		id,
	).Scan(
		&event.ID,
		&event.Title,
		&event.EventDate,
		&event.Venue,
		&event.GuestCount,
		&event.Status,
		&event.CreatedAt,
		&event.UpdatedAt,
	)

	if errors.Is(err, sql.ErrNoRows) {
		return Event{}, ErrNotFound
	}

	return event, err
}

const returningEvent = ` RETURNING id,title,event_date::text,venue,guest_count,status,created_at,updated_at`

func scanUpdate(row *sql.Row) (Event, error) {
	var e Event
	err := row.Scan(&e.ID, &e.Title, &e.EventDate, &e.Venue, &e.GuestCount, &e.Status, &e.CreatedAt, &e.UpdatedAt)
	if errors.Is(err, sql.ErrNoRows) {
		return Event{}, ErrConflict
	}
	return e, err
}

func (r *Repository) Update(ctx context.Context, id int64, input UpdateInput) (Event, error) {
	event, err := scanUpdate(r.db.QueryRowContext(ctx, `
        UPDATE events SET title=coalesce($2,title), event_date=coalesce($3::date,event_date),
            venue=coalesce($4,venue),guest_count=coalesce($5,guest_count),updated_at=clock_timestamp()
        WHERE id=$1 AND ($6::timestamptz IS NULL OR updated_at=$6)`+returningEvent,
		id, input.Title, input.EventDate, input.Venue, input.GuestCount, input.Expected))
	if errors.Is(err, ErrConflict) {
		if input.Expected == nil {
			return Event{}, ErrNotFound
		}
		if _, readErr := r.GetByID(ctx, id); readErr != nil {
			return Event{}, readErr
		}
	}
	return event, err
}

// Compare the version as well as the previous status to catch reopen cycles.
func (r *Repository) UpdateStatus(ctx context.Context, current Event, status Status) (Event, error) {
	return scanUpdate(r.db.QueryRowContext(ctx, `
        UPDATE events SET status = $2, updated_at = clock_timestamp()
        WHERE id = $1 AND status = $3 AND updated_at = $4`+returningEvent,
		current.ID, status, current.Status, current.UpdatedAt))
}

func (r *Repository) Delete(ctx context.Context, id int64) error {
	result, err := r.db.ExecContext(ctx, `DELETE FROM events WHERE id = $1`, id)
	if err != nil {
		return err
	}

	rows, err := result.RowsAffected()
	if err != nil {
		return err
	}
	if rows == 0 {
		return ErrNotFound
	}

	return nil
}
