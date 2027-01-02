// Package countdown draws how much of the year is left, for the shell to
// greet with, and tells how much of the day is over, for its prompt.
package countdown

import (
	"fmt"
	"strings"
	"time"
	"unicode/utf8"
)

// The accent is a raspberry that neither dayfox nor fish's highlighting
// uses, so the greeting stands apart from ordinary output.
const (
	accent = "\x1b[38;2;214;31;105m"
	grey   = "\x1b[38;2;131;122;114m"
	pale   = "\x1b[38;2;221;210;199m"
	onPale = "\x1b[48;2;221;210;199m"
	bold   = "\x1b[1m"
	reset  = "\x1b[0m"
)

const weeksInYear = 52

// eighths fill a cell from the left.
var eighths = []rune("▏▎▍▌▋▊▉█")

// AIDEV-NOTE: drawn here because the fonts tried were hard to read: figlet's larry3d is thin diagonals, toilet's future is thin lines and its pagga is shaded
var glyphs = map[rune][3]string{
	'0': {"█▀█", "█ █", "▀▀▀"},
	'1': {"▀█ ", " █ ", "▀▀▀"},
	'2': {"▀▀█", "█▀▀", "▀▀▀"},
	'3': {"▀▀█", "▀▀█", "▀▀▀"},
	'4': {"█ █", "▀▀█", "  ▀"},
	'5': {"█▀▀", "▀▀█", "▀▀▀"},
	'6': {"█▀▀", "█▀█", "▀▀▀"},
	'7': {"▀▀█", "  █", "  ▀"},
	'8': {"█▀█", "█▀█", "▀▀▀"},
	'9': {"█▀█", "▀▀█", "▀▀▀"},
	'.': {" ", " ", "▀"},
}

// Render draws the days left in the year now is in, today not counted, the
// same in weeks under it, and the year as a row of weeks. The numbers and
// their units are what it is for, so what they count is a grey caption at the
// foot, on the right where the weeks still to come are. A row is left empty
// above and below, so that it touches neither the window's edge nor what the
// shell prints next.
func Render(now time.Time) string {
	today := now.YearDay()
	total := time.Date(now.Year(), time.December, 31, 0, 0, 0, 0, time.UTC).YearDay()
	left := total - today

	unit := "days"
	if left == 1 {
		unit = "day"
	}
	days := digits(fmt.Sprint(left))
	weeks := digits(fmt.Sprintf("%.1f", float64(left)/7))
	width := max(utf8.RuneCountInString(days[0]), utf8.RuneCountInString(weeks[0]))

	// the day or two a year has beyond 52 weeks belong to the last cell
	week := min((today-1)/7, weeksInYear-1)
	day := min(today-7*week, len(eighths))

	return "\n" + accent + bold + tier(days, width, unit) + "\n" + tier(weeks, width, "weeks") + reset +
		" " + row(weeksInYear, week, day) + "\n" +
		grey + fmt.Sprintf("%*s", 1+weeksInYear, fmt.Sprintf("left in %d", now.Year())) + reset + "\n\n"
}

// row is a span of time as cells: the ones that are over filled, the one after
// them filled by so many eighths, at least one, and the ones to come pale.
func row(cells, over, filled int) string {
	return accent + strings.Repeat("▉", over) + onPale + string(eighths[filled-1]) + reset +
		pale + strings.Repeat("▉", cells-1-over) + reset
}

// digits is number three rows high.
func digits(number string) [3]string {
	var rows [3]string
	for _, digit := range number {
		for i, cells := range glyphs[digit] {
			rows[i] += " " + cells
		}
	}
	return rows
}

// tier is rows flush right in width cells, so that the units of two tiers
// line up, with the unit beside the middle row.
func tier(rows [3]string, width int, unit string) string {
	return fmt.Sprintf("%*s\n%*s %s\n%*s\n", width, rows[0], width, rows[1], unit, width, rows[2])
}
