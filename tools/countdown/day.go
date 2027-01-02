package countdown

import (
	"fmt"
	"time"
)

const hoursInDay = 24

// Day draws how much of the day now is in is over, on one line for a prompt:
// the day as a row of hours and the same as a percentage. The percentage keeps
// its width, so that the row stays where it is from one prompt to the next.
func Day(now time.Time) string {
	minutes := 60*now.Hour() + now.Minute()
	return row(hoursInDay, now.Hour(), 1+now.Minute()*len(eighths)/60) +
		grey + fmt.Sprintf(" %2d%%", 100*minutes/(60*hoursInDay)) + reset
}
