package worktree

import (
	"errors"
	"fmt"
	"io"
	"os/exec"
	"regexp"
	"strings"
)

// pullName is the name Claude Code gives the worktree of claude -w "#<n>";
// its WorktreeCreate hook gets that name and nothing else.
var pullName = regexp.MustCompile(`^pr-([1-9][0-9]*)$`)

// startAtPull makes branch, when it is pr-<n> and remote has pull request
// n, at that pull request's head, and reports whether it did. The head is
// kept as the local ref refs/pull/<n>/head and set as branch's upstream, so
// Remove counts a commit made on top of it as work to keep.
//
// AIDEV-NOTE: the upstream goes through remote "." because git refuses --track from a ref that is not a branch, and a copy under refs/remotes/ would be deleted by the next fetch --prune
func startAtPull(base, remote, branch string, stderr io.Writer) (bool, error) {
	m := pullName.FindStringSubmatch(branch)
	if m == nil {
		return false, nil
	}
	ref := "refs/pull/" + m[1] + "/head"
	cmd := exec.Command("git", "ls-remote", "--quiet", "--exit-code", remote, ref)
	cmd.Dir = base
	cmd.Stderr = stderr
	var exit *exec.ExitError
	switch err := cmd.Run(); {
	case errors.As(err, &exit) && exit.ExitCode() == 2:
		fmt.Fprintf(stderr, "worktree: %s has no pull request %s; %s starts at %s/HEAD\n", remote, m[1], branch, remote)
		return false, nil
	case err != nil:
		return false, fail("git ls-remote %s %s: %v", remote, ref, err)
	}
	for _, args := range [][]string{
		{"fetch", "--quiet", remote, "+" + ref + ":" + ref},
		{"branch", "--quiet", "--no-track", branch, ref},
		{"config", "branch." + branch + ".remote", "."},
		{"config", "branch." + branch + ".merge", ref},
	} {
		if _, err := git(base, stderr, args...); err != nil {
			return false, err
		}
	}
	return true, nil
}

// dropPull deletes the refs/pull/<n>/head startAtPull kept for a branch
// whose upstream was up, once the branch is gone.
func dropPull(base, up string, stderr io.Writer) error {
	if !strings.HasPrefix(up, "refs/pull/") {
		return nil
	}
	_, err := git(base, stderr, "update-ref", "-d", up)
	return err
}
