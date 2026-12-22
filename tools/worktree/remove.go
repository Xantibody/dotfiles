package worktree

import (
	"io"
	"os"
	"path/filepath"
	"strings"
)

// Remove deletes the worktree target names (a branch, a path, or "" for the
// one dir is in) and its branch, and returns the main working tree's path.
// Unless force is set, it refuses when that would lose work.
func Remove(dir, target string, force bool, stderr io.Writer) (string, error) {
	trees, err := list(dir)
	if err != nil {
		return "", err
	}
	base := trees[0].path
	t, err := find(trees, dir, target)
	if err != nil {
		return "", err
	}
	top, err := root()
	if err != nil {
		return "", err
	}
	if !force {
		if err := keepsWork(base, t); err != nil {
			return "", err
		}
	}
	if _, err := git(base, stderr, "worktree", "remove", "--force", t.path); err != nil {
		return "", err
	}
	removeEmptyParents(t.path, top)
	removeEmptyParents(t.path, filepath.Dir(base))
	if t.branch == "" {
		return base, nil
	}
	up, _ := git(base, io.Discard, "rev-parse", "--symbolic-full-name", t.branch+"@{upstream}")
	if _, err := git(base, stderr, "branch", "--quiet", "-D", t.branch); err != nil {
		return "", err
	}
	if err := dropPull(base, up, stderr); err != nil {
		return "", err
	}
	return base, nil
}

// removeEmptyParents removes the directories between stop and path that are
// left empty (feat once feat/x is gone); it does nothing when path is not
// under stop. A directory that still holds anything stays.
//
// AIDEV-NOTE: Remove calls it for root and for the directory the main working tree sits in, because the worktrees made before root existed are still there as <base>@<branch>
func removeEmptyParents(path, stop string) {
	for d := filepath.Dir(path); strings.HasPrefix(d, stop+string(filepath.Separator)); d = filepath.Dir(d) {
		if os.Remove(d) != nil {
			return
		}
	}
}

// keepsWork returns why removing t would lose work, or nil when it would
// not: its tree is clean and its branch is in the remote's HEAD or in its
// own upstream.
func keepsWork(base string, t tree) error {
	status, err := git(t.path, io.Discard, "status", "--porcelain")
	if err != nil {
		return err
	}
	if status != "" {
		return fail("%s has uncommitted changes; commit or stash them, or pass -f to delete them", t.path)
	}
	if t.branch == "" {
		return fail("%s is on no branch, so whether its commit is kept elsewhere is not checked; pass -f to delete it", t.path)
	}
	for _, holder := range holders(base, t.branch) {
		if isAncestor(base, t.branch, holder) {
			return nil
		}
	}
	return fail("%s has commits on no remote; push them, or pass -f to delete them", t.branch)
}

// holders returns the refs that keep branch's commits once it is gone: the
// remote's HEAD and the branch's upstream, those that exist.
func holders(base, branch string) []string {
	var refs []string
	if head := remoteOf(base) + "/HEAD"; hasRef(base, head) {
		refs = append(refs, head)
	}
	if up, err := git(base, io.Discard, "rev-parse", "--symbolic-full-name", branch+"@{upstream}"); err == nil {
		refs = append(refs, up)
	}
	return refs
}

func isAncestor(dir, commit, of string) bool {
	_, err := git(dir, io.Discard, "merge-base", "--is-ancestor", commit, of)
	return err == nil
}

// find returns the worktree target names, by branch or by path, or the one
// dir is in when target is "". The main working tree is never one.
func find(trees []tree, dir, target string) (tree, error) {
	want := target
	if target == "" {
		top, err := git(dir, io.Discard, "rev-parse", "--show-toplevel")
		if err != nil {
			return tree{}, err
		}
		want = top
	}
	for i, t := range trees {
		if (target != "" && t.branch == target) || samePath(t.path, want) {
			if i == 0 {
				return tree{}, fail("%s is the main worktree; only its other worktrees are removed", t.path)
			}
			return t, nil
		}
	}
	return tree{}, fail("no worktree of %s is on branch or at path %q", trees[0].path, want)
}

// samePath reports whether a and b name the same directory, through
// symlinks such as macOS's /var.
func samePath(a, b string) bool {
	ra, errA := filepath.EvalSymlinks(a)
	rb, errB := filepath.EvalSymlinks(b)
	return errA == nil && errB == nil && ra == rb
}
