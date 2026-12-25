package dashboard

import (
	"errors"
	"net/url"
	"time"
	_ "time/tzdata" // Alpine runtime has no zoneinfo package.
)

var india = func() *time.Location {
	loc, err := time.LoadLocation("Asia/Kolkata")
	if err != nil {
		panic(err)
	}
	return loc
}()

var invalidFilter = errors.New("invalid dashboard filter")

// Use civil dates for all date arithmetic. UTC here is only a calendar
// representation, never a conversion of an Indian midnight to a timestamp.
func businessDate(now time.Time) time.Time {
	y, m, d := now.In(india).Date()
	return time.Date(y, m, d, 0, 0, 0, 0, time.UTC)
}

type dateSpan struct{ from, to time.Time }

func (s dateSpan) days() int { return int(s.to.Sub(s.from)/(24*time.Hour)) + 1 }
func (s dateSpan) bounds() (any, any) {
	if s.from.IsZero() {
		return nil, nil
	}
	return s.from.Format(time.DateOnly), s.to.Format(time.DateOnly)
}
func parseSpan(q url.Values) (dateSpan, error) {
	a, err := time.Parse(time.DateOnly, q.Get("from"))
	b, endErr := time.Parse(time.DateOnly, q.Get("to"))
	if err != nil || endErr != nil || a.After(b) || a.Year() < 1900 || b.Year() > 2100 {
		return dateSpan{}, invalidFilter
	}
	return dateSpan{a, b}, nil
}

// AddDate normalizes Feb 29 into March. Comparisons instead stop at the
// last existing day in the target month.
func shiftMonth(t time.Time, months int) time.Time {
	start := t.AddDate(0, months, 1-t.Day())
	end := start.AddDate(0, 1, -1)
	return start.AddDate(0, 0, min(t.Day(), end.Day())-1)
}

type periods struct{ current, previous dateSpan }

func resolve(q url.Values, now time.Time) (periods, error) {
	today := businessDate(now)
	week := today.AddDate(0, 0, -((int(today.Weekday()) + 6) % 7))
	month := today.AddDate(0, 0, 1-today.Day())
	year := month.AddDate(0, 1-int(month.Month()), 0)
	fy := year.AddDate(0, 3, 0)
	if today.Before(fy) {
		fy = fy.AddDate(-1, 0, 0)
	}
	var p periods
	var months int
	period, compare := q.Get("period"), q.Get("compare")
	if period == "" {
		period = "this_month"
	}
	if period != "custom" && (q.Has("from") || q.Has("to")) {
		return p, invalidFilter
	}
	switch period {
	case "today", "yesterday", "this_week", "last_week", "this_month", "last_month", "this_year", "last_year", "financial_year", "all", "custom":
	default:
		return p, invalidFilter
	}
	if period == "custom" && (compare == "mom" || compare == "wow") {
		return p, invalidFilter
	}
	switch compare {
	case "wow":
		if period != "last_week" {
			period = "this_week"
		}
	case "mom":
		if period != "last_month" {
			period = "this_month"
		}
	case "", "yoy":
	default:
		return p, invalidFilter
	}
	switch period {
	case "today":
		p.current = dateSpan{today, today}
	case "yesterday":
		d := today.AddDate(0, 0, -1)
		p.current = dateSpan{d, d}
	case "this_week":
		p.current = dateSpan{week, today}
	case "last_week":
		p.current = dateSpan{week.AddDate(0, 0, -7), week.AddDate(0, 0, -1)}
	case "this_month":
		p.current = dateSpan{month, today}
		months = -1
	case "last_month":
		p.current = dateSpan{month.AddDate(0, -1, 0), month.AddDate(0, 0, -1)}
		months = -1
	case "this_year":
		p.current = dateSpan{year, today}
		months = -12
	case "last_year":
		p.current = dateSpan{year.AddDate(-1, 0, 0), year.AddDate(0, 0, -1)}
		months = -12
	case "financial_year":
		p.current = dateSpan{fy, today}
		months = -12
	case "all":
		return p, nil
	case "custom":
		var err error
		p.current, err = parseSpan(q)
		if err != nil {
			return p, err
		}
	default:
		return p, invalidFilter
	}
	if compare == "yoy" {
		months = -12
	}
	a, b := p.current.from, p.current.to
	switch {
	case months != 0:
		p.previous = dateSpan{shiftMonth(a, months), shiftMonth(b, months)}
		if period == "last_month" || period == "last_year" {
			p.previous.to = shiftMonth(b.AddDate(0, 0, 1), months).AddDate(0, 0, -1)
		}
	case period == "this_week" || period == "last_week":
		p.previous = dateSpan{a.AddDate(0, 0, -7), b.AddDate(0, 0, -7)}
	default:
		p.previous = dateSpan{a.AddDate(0, 0, -p.current.days()), a.AddDate(0, 0, -1)}
	}
	return p, nil
}
