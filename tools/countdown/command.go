package countdown

import (
	"fmt"
	"time"

	"github.com/spf13/cobra"
)

// Command returns `rat countdown`.
func Command() *cobra.Command {
	return &cobra.Command{
		Use:   "countdown",
		Short: "Draw the days and the weeks left in the year",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			_, err := fmt.Fprint(cmd.OutOrStdout(), Render(time.Now()))
			return err
		},
	}
}
