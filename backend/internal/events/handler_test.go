package events

import (
	"strings"
	"testing"
)

func TestDecodeUpdateRejectsMalformedBodies(t *testing.T) {
	for _, body := range []string{`{"title":null}`, `{"title":"a","title":"b"}`, `[]`, `null`, `{"title":"a"}{}`, `{"title":"a"`, `{"guest_count":"0"}`, `{"status":"running"}`} {
		if _, err := decodeUpdate(strings.NewReader(body)); err == nil {
			t.Errorf("accepted %s", body)
		}
	}
}

func TestUpdateFields(t *testing.T) {
	input, err := decodeUpdate(strings.NewReader(`{"title":"  Lunch  ","guest_count":0}`))
	if err != nil {
		t.Fatal(err)
	}
	if err = validateFields(&input); err != nil {
		t.Fatal(err)
	}
	if input.Title == nil || *input.Title != "Lunch" || input.GuestCount == nil || *input.GuestCount != 0 || input.Venue != nil || input.EventDate != nil {
		t.Fatalf("patch lost field presence: %+v", input)
	}
	for _, body := range []string{`{}`, `{"title":"  "}`, `{"venue":"\u0000"}`, `{"event_date":"2027-02-29"}`, `{"event_date":"2101-01-01"}`, `{"guest_count":-1}`, `{"guest_count":2147483648}`} {
		fields, err := decodeUpdate(strings.NewReader(body))
		if err == nil && validateFields(&fields) == nil {
			t.Errorf("accepted invalid event patch %s", body)
		}
	}
}
