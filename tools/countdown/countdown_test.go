package countdown

import (
	"regexp"
	"strings"
	"testing"
	"time"

	"github.com/google/go-cmp/cmp"
)

var colour = regexp.MustCompile("\x1b\\[[0-9;]*m")

// plain is what Render draws on the day, without colours, the empty rows
// around it and the spaces that end a row.
func plain(year int, month time.Month, day int) []string {
	out := colour.ReplaceAllString(Render(time.Date(year, month, day, 23, 59, 0, 0, time.Local)), "")
	rows := strings.Split(strings.Trim(out, "\n"), "\n")
	for i := range rows {
		rows[i] = strings.TrimRight(rows[i], " ")
	}
	return rows
}

// weeks is the row of 52 with this one drawn as now and rest to come.
func weeks(now string, rest int) string {
	return " " + strings.Repeat("▉", 51-rest) + now + strings.Repeat("▉", rest)
}

func TestRender(t *testing.T) {
	tests := []struct {
		name  string
		year  int
		month time.Month
		day   int
		want  []string
	}{
		{"today is not counted", 2027, time.January, 2, []string{
			"   ▀▀█ █▀▀ ▀▀█",
			"   ▀▀█ █▀█ ▀▀█ days",
			"   ▀▀▀ ▀▀▀ ▀▀▀",
			"",
			" █▀▀ ▀█    █▀█",
			" ▀▀█  █    ▀▀█ weeks",
			" ▀▀▀ ▀▀▀ ▀ ▀▀▀",
			weeks("▎", 51),
			strings.Repeat(" ", 41) + "left in 2027",
		}},
		{"a leap year has one day more", 2028, time.January, 2, []string{
			"   ▀▀█ █▀▀ █ █",
			"   ▀▀█ █▀█ ▀▀█ days",
			"   ▀▀▀ ▀▀▀   ▀",
			"",
			" █▀▀ ▀▀█   █▀█",
			" ▀▀█ █▀▀   █ █ weeks",
			" ▀▀▀ ▀▀▀ ▀ ▀▀▀",
			weeks("▎", 51),
			strings.Repeat(" ", 41) + "left in 2028",
		}},
		{"whole weeks keep their decimal", 2027, time.December, 17, []string{
			"   ▀█  █ █",
			"    █  ▀▀█ days",
			"   ▀▀▀   ▀",
			"",
			" ▀▀█   █▀█",
			" █▀▀   █ █ weeks",
			" ▀▀▀ ▀ ▀▀▀",
			weeks("▏", 1),
			strings.Repeat(" ", 41) + "left in 2027",
		}},
		{"one day left is a day, not days", 2027, time.December, 30, []string{
			"       ▀█",
			"        █  day",
			"       ▀▀▀",
			"",
			" █▀█   ▀█",
			" █ █    █  weeks",
			" ▀▀▀ ▀ ▀▀▀",
			weeks("▉", 0),
			strings.Repeat(" ", 41) + "left in 2027",
		}},
		{"the last day has nothing left", 2027, time.December, 31, []string{
			"       █▀█",
			"       █ █ days",
			"       ▀▀▀",
			"",
			" █▀█   █▀█",
			" █ █   █ █ weeks",
			" ▀▀▀ ▀ ▀▀▀",
			weeks("█", 0),
			strings.Repeat(" ", 41) + "left in 2027",
		}},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if diff := cmp.Diff(tt.want, plain(tt.year, tt.month, tt.day)); diff != "" {
				t.Errorf("Render (-want +got):\n%s", diff)
			}
		})
	}
}

func TestRenderFillsTheWeeksThatAreOver(t *testing.T) {
	// 2 July 2027 is day 183: 26 weeks are over and this is the first day of the next
	out := Render(time.Date(2027, time.July, 2, 0, 0, 0, 0, time.Local))
	_, got, _ := strings.Cut(out, reset)
	want := " " + accent + strings.Repeat("▉", 26) + onPale + "▏" + reset +
		pale + strings.Repeat("▉", 25) + reset + "\n" +
		grey + strings.Repeat(" ", 41) + "left in 2027" + reset + "\n\n"
	if diff := cmp.Diff(want, got); diff != "" {
		t.Errorf("weeks and caption (-want +got):\n%s", diff)
	}
}

func TestRenderKeepsARowEmptyAboveAndBelow(t *testing.T) {
	out := colour.ReplaceAllString(Render(time.Date(2027, time.January, 2, 0, 0, 0, 0, time.Local)), "")
	if !strings.HasPrefix(out, "\n ") {
		t.Errorf("Render starts with %q, want one empty row", out[:min(len(out), 8)])
	}
	if !strings.HasSuffix(out, "left in 2027\n\n") {
		t.Errorf("Render ends with %q, want one empty row", out[max(0, len(out)-16):])
	}
}
