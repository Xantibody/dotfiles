package countdown

import (
	"fmt"
	"time"

	"github.com/spf13/cobra"
)

// Command returns `rat countdown` and, under it, `day`.
func Command() *cobra.Command {
	cmd := &cobra.Command{
		Use:   "countdown",
		Short: "Draw the days and the weeks left in the year",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			_, err := fmt.Fprint(cmd.OutOrStdout(), Render(time.Now()))
			return err
		},
	}
	cmd.AddCommand(&cobra.Command{
		Use:   "day",
		Short: "Print how much of today is over as a percentage, for a prompt",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			_, err := fmt.Fprintln(cmd.OutOrStdout(), Day(time.Now()))
			return err
		},
	})
	return cmd
}
