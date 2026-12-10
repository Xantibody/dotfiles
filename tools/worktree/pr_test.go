package worktree

import (
	"bytes"
	"path/filepath"
	"strings"
	"testing"
)

// openPull pushes a commit of its own to the remote's refs/pull/<n>/head,
// as GitHub does for pull request n, and returns that commit.
func openPull(t *testing.T, repo, n string) string {
	t.Helper()
	other := filepath.Join(filepath.Dir(repo), "pull-"+n)
	gitT(t, filepath.Dir(repo), "clone", "-q", filepath.Join(filepath.Dir(repo), "remote.git"), other)
	write(t, filepath.Join(other, "pull"), n)
	gitT(t, other, "add", "pull")
	gitT(t, other, "commit", "-q", "-m", "pull "+n)
	gitT(t, other, "push", "-q", "origin", "HEAD:refs/pull/"+n+"/head")
	return gitT(t, other, "rev-parse", "HEAD")
}

// claude -w "#7" hands the WorktreeCreate hook only the name pr-7, so a
// branch of that name that exists nowhere starts at pull request 7's head.
func TestAddStartsPrNAtThePullRequestsHead(t *testing.T) {
	repo := fresh(t)
	head := openPull(t, repo, "7")
	path, err := Add(repo, "pr-7", "", &bytes.Buffer{})
	if err != nil {
		t.Fatal(err)
	}
	if got := gitT(t, path, "rev-parse", "HEAD"); got != head {
		t.Errorf("HEAD = %s, want pull request 7's head %s", got, head)
	}
	if got := gitT(t, path, "branch", "--show-current"); got != "pr-7" {
		t.Errorf("branch = %q, want pr-7", got)
	}
	if got := gitT(t, path, "rev-parse", "--symbolic-full-name", "@{upstream}"); got != "refs/pull/7/head" {
		t.Errorf("upstream = %q, want refs/pull/7/head", got)
	}
}

func TestAddOfPrNWithNoSuchPullRequestCutsFromTheRemoteHead(t *testing.T) {
	repo := fresh(t)
	var stderr bytes.Buffer
	path, err := Add(repo, "pr-8", "", &stderr)
	if err != nil {
		t.Fatal(err)
	}
	if got, want := gitT(t, path, "rev-parse", "HEAD"), gitT(t, repo, "rev-parse", "origin/HEAD"); got != want {
		t.Errorf("HEAD = %s, want origin/HEAD %s", got, want)
	}
	if !strings.Contains(stderr.String(), "pull request 8") {
		t.Errorf("stderr = %q, want a note that pull request 8 was not found", stderr.String())
	}
}

func TestAddOfPrNPrefersABranchOfThatName(t *testing.T) {
	repo := fresh(t)
	openPull(t, repo, "9")
	tip := pushFromSeed(t, repo, "branch")
	gitT(t, filepath.Join(filepath.Dir(repo), "other"), "push", "-q", "origin", "HEAD:pr-9")
	path, err := Add(repo, "pr-9", "", &bytes.Buffer{})
	if err != nil {
		t.Fatal(err)
	}
	if got := gitT(t, path, "rev-parse", "HEAD"); got != tip {
		t.Errorf("HEAD = %s, want the branch pr-9's %s", got, tip)
	}
}

// The pull request's head is the branch's upstream, so leaving the
// worktree as it came is removed and a commit made in it is kept.
func TestRemoveOfAPullRequestWorktreeKeepsOnlyNewCommits(t *testing.T) {
	repo := fresh(t)
	openPull(t, repo, "7")
	path, err := Add(repo, "pr-7", "", &bytes.Buffer{})
	if err != nil {
		t.Fatal(err)
	}
	write(t, filepath.Join(path, "fix"), "fix")
	gitT(t, path, "add", "fix")
	gitT(t, path, "commit", "-q", "-m", "fix")
	if _, err := Remove(repo, "pr-7", false, &bytes.Buffer{}); err == nil || !exists(path) {
		t.Fatalf("Remove deleted a commit made on the pull request (err %v)", err)
	}
	gitT(t, path, "reset", "-q", "--hard", "@{upstream}")
	if _, err := Remove(repo, "pr-7", false, &bytes.Buffer{}); err != nil {
		t.Fatal(err)
	}
	if exists(path) {
		t.Errorf("%s is still there", path)
	}
	if out := gitT(t, repo, "for-each-ref", "refs/pull/", "refs/heads/pr-7"); out != "" {
		t.Errorf("left behind:\n%s", out)
	}
}
