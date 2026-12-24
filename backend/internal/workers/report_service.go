package workers

import (
	"context"
	"fmt"
	"net/url"
	"slices"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"
)

func resolveRange(now time.Time, v url.Values) (reportRange, error) {
	today := now.In(workerBusinessLocation)
	y, m, d := today.Date()
	date := func(year int, month time.Month, day int) time.Time {
		return time.Date(year, month, day, 0, 0, 0, 0, workerBusinessLocation)
	}
	var start, end time.Time
	period := v.Get("period")
	if !v.Has("period") {
		period = "this_month"
	}
	if period != "custom" && (v.Has("from") || v.Has("to")) {
		return reportRange{}, ErrInvalidInput
	}
	switch period {
	case "today":
		start = date(y, m, d)
		end = start
	case "all_time":
		return reportRange{Period: period}, nil
	case "this_week", "last_week":
		start = date(y, m, d-(int(today.Weekday())+6)%7)
		if period == "last_week" {
			start = start.AddDate(0, 0, -7)
		}
		end = start.AddDate(0, 0, 6)
	case "this_month", "last_month":
		if period == "last_month" {
			m--
		}
		start, end = date(y, m, 1), date(y, m+1, 0)
	case "this_year", "last_year":
		if period == "last_year" {
			y--
		}
		start, end = date(y, 1, 1), date(y, 12, 31)
	case "custom":
		var err error
		start, err = time.Parse(time.DateOnly, v.Get("from"))
		if err != nil || start.Year() < 1 {
			return reportRange{}, ErrInvalidInput
		}
		end, err = time.Parse(time.DateOnly, v.Get("to"))
		if err != nil || end.Before(start) {
			return reportRange{}, ErrInvalidInput
		}
	default:
		return reportRange{}, ErrInvalidInput
	}
	from, to := start.Format(time.DateOnly), end.Format(time.DateOnly)
	return reportRange{period, &from, &to}, nil
}

func reportOptions(kind string, id int64, now time.Time, v url.Values) (reportQuery, error) {
	period, err := resolveRange(now, v)
	if err != nil {
		return reportQuery{}, fmt.Errorf("%w: invalid reporting period or dates", ErrInvalidInput)
	}
	q := reportQuery{reportRange: period, Kind: kind, WorkerID: id, Today: now.In(workerBusinessLocation).Format(time.DateOnly), Page: 1, Size: 20}
	var sorts, filters []string
	switch kind {
	case "serving":
		sorts = []string{"date", "headcount", "wages", "outstanding", "rate"}
	case "directory":
		sorts = []string{"earned", "name", "worked", "allocated", "outstanding"}
		filters = []string{"all", "active", "inactive", "outstanding", "earned", "unconfirmed"}
	case "rankings":
		sorts = []string{"earned", "worked", "cash", "allocated", "outstanding", "average"}
	case "outstanding":
		sorts = []string{"outstanding", "oldest"}
	case "events":
		sorts = []string{"date", "recent"}
		filters = []string{"all", "unconfirmed", "outstanding"}
	case "summary", "earnings", "payments":
	default:
		return q, ErrInvalidInput
	}
	if len(sorts) > 0 {
		q.Sort = sorts[0]
	}
	if len(filters) > 0 {
		q.Filter = filters[0]
	}
	for k, values := range v {
		if len(values) != 1 {
			return q, ErrInvalidInput
		}
		val := values[0]
		switch k {
		case "period", "from", "to":
		case "page", "page_size":
			n, err := strconv.ParseUint(val, 10, 31)
			if err != nil || n == 0 || kind == "summary" || kind == "earnings" {
				return q, ErrInvalidInput
			}
			if k == "page" {
				q.Page = int(n)
			} else if n <= 100 {
				q.Size = int(n)
			} else {
				return q, ErrInvalidInput
			}
		case "search":
			if (kind != "directory" && kind != "outstanding") || !utf8.ValidString(val) || strings.ContainsRune(val, 0) || utf8.RuneCountInString(val) > 150 {
				return q, ErrInvalidInput
			}
			q.Search = strings.TrimSpace(val)
		case "filter":
			if !slices.Contains(filters, val) {
				return q, ErrInvalidInput
			}
			q.Filter = val
		case "sort":
			if !slices.Contains(sorts, val) {
				return q, ErrInvalidInput
			}
			q.Sort = val
		default:
			return q, ErrInvalidInput
		}
	}
	return q, nil
}

func (s *Service) report(ctx context.Context, kind string, id int64, v url.Values) (any, error) {
	q, err := reportOptions(kind, id, s.now(), v)
	if err != nil {
		return nil, err
	}
	return s.repository.Report(ctx, q)
}
