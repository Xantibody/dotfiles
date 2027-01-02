package countdown

import (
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
		{"midnight has nothing over", 0, 0, "0%"},
		{"a part of a percent is not counted yet", 8, 36, "35%"},
		{"noon is half", 12, 0, "50%"},
		{"the last minute is not yet the whole day", 23, 59, "99%"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			now := time.Date(2027, time.January, 2, tt.hour, tt.minute, 0, 0, time.Local)
			if diff := cmp.Diff(grey+tt.want+reset, Day(now)); diff != "" {
				t.Errorf("Day (-want +got):\n%s", diff)
			}
		})
	}
}
