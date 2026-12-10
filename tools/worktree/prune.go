package worktree

import (
	"io"
	"slices"
)

// Prunable fetches and returns, sorted, the paths of the worktrees beside
// the repository dir is in that have nothing to lose: unlocked, on a branch,
// clean, and with no commit outside the remote's HEAD. Those are the merged
// ones and the ones never worked in, such as the worktrees Claude Code makes
// for subagents through the WorktreeCreate hook and never removes.
func Prunable(dir string, stderr io.Writer) ([]string, error) {
	trees, err := list(dir)
	if err != nil {
		return nil, err
	}
	base := trees[0].path
	if _, err := git(base, stderr, "fetch", "--quiet", "--prune", "--all"); err != nil {
		return nil, err
	}
	head := remoteOf(base) + "/HEAD"
	if !hasRef(base, head) {
		return nil, fail("%s is not set in %s; run git remote set-head %s --auto", head, base, remoteOf(base))
	}
	var paths []string
	for _, t := range trees[1:] {
		if t.locked || t.branch == "" || !isAncestor(base, t.branch, head) {
			continue
		}
		if status, err := git(t.path, io.Discard, "status", "--porcelain"); err != nil || status != "" {
			continue
		}
		paths = append(paths, t.path)
	}
	slices.Sort(paths)
	return paths, nil
}
