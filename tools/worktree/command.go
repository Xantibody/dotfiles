package worktree

import (
	"fmt"
	"os"

	"github.com/spf13/cobra"
)

// Command returns `rat worktree` with add, remove and prune.
func Command() *cobra.Command {
	cmd := &cobra.Command{
		Use:   "worktree",
		Short: "Git worktrees under ~/.local/share/worktrees, by repository and branch",
	}

	var baseRef string
	add := &cobra.Command{
		Use:   "add <branch>",
		Short: "Make (or find) the worktree for branch and print its path",
		Args:  cobra.ExactArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			dir, err := os.Getwd()
			if err != nil {
				return err
			}
			path, err := Add(dir, args[0], baseRef, cmd.ErrOrStderr())
			if err != nil {
				return err
			}
			fmt.Fprintln(cmd.OutOrStdout(), path)
			return nil
		},
	}
	add.Flags().StringVar(&baseRef, "base", "", "ref a new branch starts at (default: the fetched remote HEAD)")

	var force bool
	remove := &cobra.Command{
		Use:   "remove [<branch>|<path>]",
		Short: "Remove a worktree and its branch, refusing to lose work; print the main worktree's path",
		Args:  cobra.MaximumNArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			dir, err := os.Getwd()
			if err != nil {
				return err
			}
			target := ""
			if len(args) == 1 {
				target = args[0]
			}
			base, err := Remove(dir, target, force, cmd.ErrOrStderr())
			if err != nil {
				return err
			}
			fmt.Fprintln(cmd.OutOrStdout(), base)
			return nil
		},
	}
	remove.Flags().BoolVarP(&force, "force", "f", false, "remove even with uncommitted changes or commits on no remote")

	var yes bool
	prune := &cobra.Command{
		Use:   "prune [--yes]",
		Short: "List the worktrees with nothing to lose (merged or never used); remove them with --yes",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			dir, err := os.Getwd()
			if err != nil {
				return err
			}
			paths, err := Prunable(dir, cmd.ErrOrStderr())
			if err != nil {
				return err
			}
			for _, p := range paths {
				if yes {
					if _, err := Remove(dir, p, false, cmd.ErrOrStderr()); err != nil {
						return err
					}
				}
				fmt.Fprintln(cmd.OutOrStdout(), p)
			}
			if !yes && len(paths) > 0 {
				fmt.Fprintln(cmd.ErrOrStderr(), "worktree: pass --yes to remove these")
			}
			return nil
		},
	}
	prune.Flags().BoolVar(&yes, "yes", false, "remove the worktrees listed")

	cmd.AddCommand(add, remove, prune)
	return cmd
}
