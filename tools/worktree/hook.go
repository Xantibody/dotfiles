package worktree

import (
	"encoding/json"
	"fmt"
	"io"

	"github.com/spf13/cobra"
)

// hookInput is the part of a WorktreeCreate or WorktreeRemove hook's JSON
// these hooks read.
type hookInput struct {
	Cwd          string `json:"cwd"`
	Name         string `json:"name"`
	WorktreePath string `json:"worktree_path"`
}

func readHook(stdin io.Reader) (hookInput, error) {
	var in hookInput
	if err := json.NewDecoder(stdin).Decode(&in); err != nil {
		return in, fail("read hook input: %v", err)
	}
	return in, nil
}

// CreateHook returns `rat hook worktree-create`, Claude Code's
// WorktreeCreate hook: claude -w, EnterWorktree and a subagent's
// isolation: worktree get the worktree Add makes for name instead of
// .claude/worktrees/<name>, and the path printed last is the worktree
// Claude enters. claude -w "#<n>" arrives as the name pr-<n>, which Add
// starts at pull request n's head.
func CreateHook() *cobra.Command {
	return &cobra.Command{
		Use:   "worktree-create",
		Short: "WorktreeCreate hook: make the worktree for name as rat worktree add does and print its path",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			in, err := readHook(cmd.InOrStdin())
			if err != nil {
				return err
			}
			if in.Name == "" {
				return fail("the WorktreeCreate input has no name")
			}
			path, err := Add(in.Cwd, in.Name, "", cmd.ErrOrStderr())
			if err != nil {
				return err
			}
			fmt.Fprintln(cmd.OutOrStdout(), path)
			return nil
		},
	}
}

// RemoveHook returns `rat hook worktree-remove`, Claude Code's
// WorktreeRemove hook: it removes the worktree and its branch as rat
// worktree remove does, refusing to lose work. A refusal exits non-zero
// and leaves the directory, which Claude reports as kept.
func RemoveHook() *cobra.Command {
	return &cobra.Command{
		Use:   "worktree-remove",
		Short: "WorktreeRemove hook: remove the worktree and its branch as rat worktree remove does",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, _ []string) error {
			in, err := readHook(cmd.InOrStdin())
			if err != nil {
				return err
			}
			if in.WorktreePath == "" {
				return fail("the WorktreeRemove input has no worktree_path")
			}
			_, err = Remove(in.WorktreePath, in.WorktreePath, false, cmd.ErrOrStderr())
			return err
		},
	}
}
