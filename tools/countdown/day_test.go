package countdown

import (
	"strings"
	"testing"
	"time"

	"github.com/google/go-cmp/cmp"
)

func TestDay(t *testing.T) {
	tests := []struct {
		name         string
		hour, minute int
		want         string
	}{
		{"midnight has nothing over", 0, 0, "▏" + strings.Repeat("▉", 23) + "  0%"},
		{"an hour fills up an eighth at a time", 8, 36, strings.Repeat("▉", 8) + "▋" + strings.Repeat("▉", 15) + " 35%"},
		{"noon is half", 12, 0, strings.Repeat("▉", 12) + "▏" + strings.Repeat("▉", 11) + " 50%"},
		{"the last minute is not yet the whole day", 23, 59, strings.Repeat("▉", 23) + "█ 99%"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			now := time.Date(2027, time.January, 2, tt.hour, tt.minute, 0, 0, time.Local)
			got := colour.ReplaceAllString(Day(now), "")
			if diff := cmp.Diff(tt.want, got); diff != "" {
				t.Errorf("Day (-want +got):\n%s", diff)
			}
		})
	}
}

func TestDayFillsTheHoursThatAreOver(t *testing.T) {
	got := Day(time.Date(2027, time.January, 2, 12, 0, 0, 0, time.Local))
	want := accent + strings.Repeat("▉", 12) + onPale + "▏" + reset +
		pale + strings.Repeat("▉", 11) + reset +
		grey + " 50%" + reset
	if diff := cmp.Diff(want, got); diff != "" {
		t.Errorf("Day (-want +got):\n%s", diff)
	}
}
