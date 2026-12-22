// Package worktree is `rat worktree`: git worktrees kept under one directory
// of their own (root), each at its repository's path from home and its branch
// (place). Those made beside the repository as <base>@<branch>, as this did
// before, are still found and removed.
//
//	rat worktree add <branch> [--base <ref>]  make or find the worktree; its path on stdout
//	rat worktree remove [-f] [<branch>|<path>] remove it and its branch unless that loses work
//	rat worktree prune [--yes]                list (and with --yes remove) the ones with nothing to lose
//	rat hook worktree-create / worktree-remove  the same, as Claude Code's WorktreeCreate / WorktreeRemove hooks
//
// A new worktree gets the gitignored files .worktreeinclude names, the file
// Claude Code reads for the worktrees it makes itself. A branch named
// pr-<n> that exists nowhere starts at pull request n's head, the worktree
// claude -w "#<n>" asks for.
//
// AIDEV-NOTE: Claude Code's own .claude/worktrees/<name> on branch worktree-<name> was dropped so that a session's, a subagent's and a hand-made worktree share one layout; the cost is that Claude never removes a hook-made subagent worktree, which prune covers
// AIDEV-NOTE: replaces kawarimidoll/ha, of which only new / del / gone were ever used; its hooks (.ha/hooks) and get / mv / extract / copy / link were not carried over, and pr only as the pr-<n> branch name
package worktree

import (
	"bytes"
	"fmt"
	"io"
	"os/exec"
	"slices"
	"strings"

	"github.com/Xantibody/dotfiles/tools/internal/cli"
)

func fail(format string, a ...any) error {
	return &cli.ExitError{Code: 1, Msg: "worktree: " + fmt.Sprintf(format, a...)}
}

// Add makes the worktree for branch of the repository dir is in, at place,
// and returns its path; when branch already has one, it returns that. A new
// branch starts at baseRef, or at the remote's HEAD when baseRef is "".
func Add(dir, branch, baseRef string, stderr io.Writer) (string, error) {
	trees, err := list(dir)
	if err != nil {
		return "", err
	}
	for _, t := range trees {
		if t.branch == branch {
			return t.path, nil
		}
	}
	base := trees[0].path
	path, err := place(base, branch)
	if err != nil {
		return "", err
	}
	opts, commit, err := checkout(base, branch, baseRef, stderr)
	if err != nil {
		return "", err
	}
	args := append(append([]string{"worktree", "add", "--quiet"}, opts...), path, commit)
	if _, err := git(base, stderr, args...); err != nil {
		return "", err
	}
	return path, copyIncluded(base, path, stderr)
}

// checkout returns the options and the commit git worktree add takes for
// branch: the branch itself when it exists here, a new branch at baseRef
// when one is given, a branch tracking the remote's when only a remote has
// it, the pull request's head for pr-<n> (startAtPull), and otherwise a new
// branch at the freshly fetched remote HEAD.
func checkout(base, branch, baseRef string, stderr io.Writer) ([]string, string, error) {
	if hasRef(base, "refs/heads/"+branch) {
		return nil, branch, nil
	}
	if baseRef != "" {
		return []string{"--no-track", "-b", branch}, baseRef, nil
	}
	remote := remoteOf(base)
	if _, err := git(base, io.Discard, "remote", "get-url", remote); err != nil {
		return nil, "", fail("%s has no remote %s to start %s from; pass --base <ref>", base, remote, branch)
	}
	if _, err := git(base, stderr, "fetch", "--quiet", "--prune", "--all"); err != nil {
		return nil, "", err
	}
	if tracked := remoteBranch(base, branch); tracked != "" {
		return []string{"--track", "-b", branch}, tracked, nil
	}
	if made, err := startAtPull(base, remote, branch, stderr); err != nil || made {
		return nil, branch, err
	}
	head := remote + "/HEAD"
	if !hasRef(base, head) {
		return nil, "", fail("%s is not set in %s; run git remote set-head %s --auto, or pass --base <ref>", head, base, remote)
	}
	return []string{"--no-track", "-b", branch}, head, nil
}

// remoteBranch returns the remote-tracking branch named branch, origin's
// first (a fork's own branches live there), or "" when no remote has one.
func remoteBranch(base, branch string) string {
	out, _ := git(base, io.Discard, "remote")
	remotes := strings.Fields(out)
	if i := slices.Index(remotes, "origin"); i > 0 {
		remotes[0], remotes[i] = remotes[i], remotes[0]
	}
	for _, r := range remotes {
		if hasRef(base, "refs/remotes/"+r+"/"+branch) {
			return r + "/" + branch
		}
	}
	return ""
}

func hasRef(dir, ref string) bool {
	_, err := git(dir, io.Discard, "rev-parse", "--verify", "--quiet", ref)
	return err == nil
}

// remoteOf returns the remote whose HEAD new branches start from: upstream
// when it has one (a fork's source), otherwise origin.
func remoteOf(base string) string {
	if hasRef(base, "refs/remotes/upstream/HEAD") {
		return "upstream"
	}
	return "origin"
}

// tree is one worktree as git worktree list --porcelain gives it.
type tree struct {
	path   string
	branch string // without refs/heads/; "" when detached
	locked bool
}

// list returns the worktrees of the repository dir is in, the main working
// tree first.
func list(dir string) ([]tree, error) {
	out, err := git(dir, io.Discard, "worktree", "list", "--porcelain")
	if err != nil {
		return nil, fail("%s is not in a git repository", dir)
	}
	var trees []tree
	for block := range strings.SplitSeq(out, "\n\n") {
		var t tree
		for line := range strings.SplitSeq(block, "\n") {
			switch {
			case strings.HasPrefix(line, "worktree "):
				t.path = strings.TrimPrefix(line, "worktree ")
			case strings.HasPrefix(line, "branch refs/heads/"):
				t.branch = strings.TrimPrefix(line, "branch refs/heads/")
			case line == "locked" || strings.HasPrefix(line, "locked "):
				t.locked = true
			}
		}
		if t.path != "" {
			trees = append(trees, t)
		}
	}
	if len(trees) == 0 {
		return nil, fail("git worktree list printed no worktree for %s", dir)
	}
	return trees, nil
}

// git runs git in dir and returns its stdout without the last newline; its
// stderr goes to stderr.
func git(dir string, stderr io.Writer, args ...string) (string, error) {
	var out, errOut bytes.Buffer
	cmd := exec.Command("git", args...)
	cmd.Dir = dir
	cmd.Stdout = &out
	cmd.Stderr = io.MultiWriter(stderr, &errOut)
	if err := cmd.Run(); err != nil {
		return "", fail("git %s: %v: %s", strings.Join(args, " "), err, strings.TrimSpace(errOut.String()))
	}
	return strings.TrimSuffix(out.String(), "\n"), nil
}
