package events

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"time"
	"unicode/utf8"
)

type Service struct {
	repository *Repository
}

func NewService(repository *Repository) *Service {
	return &Service{repository: repository}
}

type CreateInput struct {
	Title      string
	EventDate  string
	Venue      string
	GuestCount int
	Status     Status
}

func (s *Service) Create(
	ctx context.Context,
	input CreateInput,
) (Event, error) {
	if err := s.validateCreateInput(&input); err != nil {
		return Event{}, err
	}

	return s.repository.Create(
		ctx,
		input.Title,
		input.EventDate,
		input.Venue,
		input.GuestCount,
		input.Status,
	)
}

// A nil field means omitted. Explicit nulls are rejected by the HTTP decoder.
type UpdateInput struct {
	Title      *string
	EventDate  *string
	Venue      *string
	GuestCount *int
	Expected   *time.Time
}

type validationError string

func (v validationError) Error() string { return string(v) }

var ErrConflict = errors.New("event changed")

func validateFields(input *UpdateInput) error {
	if input.Title == nil && input.Venue == nil && input.EventDate == nil && input.GuestCount == nil {
		return validationError("Supply at least one event field")
	}
	for _, field := range []*string{input.Title, input.Venue} {
		if field == nil {
			continue
		}
		v := strings.TrimSpace(*field)
		if v == "" || utf8.RuneCountInString(v) > 255 || strings.ContainsRune(v, 0) {
			return validationError("Title and venue must each contain 1 to 255 characters")
		}
		*field = v
	}
	if input.EventDate != nil {
		d, err := time.Parse(time.DateOnly, *input.EventDate)
		if err != nil || d.Year() < 1900 || d.Year() > 2100 {
			return validationError("event_date must be a valid YYYY-MM-DD date from 1900 to 2100")
		}
	}
	if input.GuestCount != nil && (*input.GuestCount < 0 || *input.GuestCount > 2147483647) {
		return validationError("guest_count must be between 0 and 2147483647")
	}
	return nil
}

func (s *Service) Update(ctx context.Context, id int64, input UpdateInput) (Event, error) {
	if id <= 0 {
		return Event{}, validationError("Invalid event ID")
	}
	if err := validateFields(&input); err != nil {
		return Event{}, err
	}
	return s.repository.Update(ctx, id, input)
}

func (s *Service) validateCreateInput(input *CreateInput) error {
	fields := UpdateInput{Title: &input.Title, Venue: &input.Venue, EventDate: &input.EventDate, GuestCount: &input.GuestCount}
	if err := validateFields(&fields); err != nil {
		return err
	}

	if input.Status == "" {
		input.Status = StatusUpcoming
	}

	if !input.Status.Valid() {
		return validationError(
			"status must be one of upcoming, running, completed",
		)
	}

	return nil
}

func (s *Service) List(ctx context.Context) ([]Event, error) {
	return s.repository.List(ctx)
}

func (s *Service) GetByID(
	ctx context.Context,
	id int64,
) (Event, error) {
	return s.repository.GetByID(ctx, id)
}

func (s *Service) UpdateStatus(
	ctx context.Context,
	id int64,
	status Status,
) (Event, error) {
	if id <= 0 {
		return Event{}, fmt.Errorf("event id must be greater than zero")
	}

	if !status.Valid() {
		return Event{}, validationError(
			"status must be one of upcoming, running, completed",
		)
	}

	event, err := s.repository.GetByID(ctx, id)
	if err != nil {
		return Event{}, err
	}

	if !validStatusTransition(event.Status, status) {
		return Event{}, fmt.Errorf("invalid status transition from %s to %s: %w", event.Status, status, ErrConflict)
	}

	return s.repository.UpdateStatus(ctx, event, status)
}

func (s *Service) Delete(ctx context.Context, id int64) error {
	if id <= 0 {
		return fmt.Errorf("event id must be greater than zero")
	}

	return s.repository.Delete(ctx, id)
}

func validStatusTransition(
	from Status,
	to Status,
) bool {
	switch from {
	case StatusUpcoming:
		return to == StatusRunning
	case StatusRunning:
		return to == StatusCompleted || to == StatusUpcoming
	case StatusCompleted:
		return to == StatusRunning
	default:
		return false
	}
}
