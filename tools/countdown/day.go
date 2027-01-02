package countdown

import (
	"fmt"
	"time"
)

const minutesInDay = 24 * 60

// Day is how much of the day now is in is over, as a grey percentage for a
// prompt.
func Day(now time.Time) string {
	minutes := 60*now.Hour() + now.Minute()
	return grey + fmt.Sprintf("%d%%", 100*minutes/minutesInDay) + reset
}
