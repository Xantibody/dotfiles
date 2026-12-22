package worktree

import (
	"bytes"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
)

// fresh makes a bare remote with one commit on main and a clone of it named
// repo, both under a temporary home with a git config of their own, moves
// into the clone and returns its path.
func fresh(t *testing.T) string {
	t.Helper()
	home := t.TempDir()
	t.Setenv("HOME", home)
	t.Setenv("XDG_DATA_HOME", "")
	t.Setenv("GIT_CONFIG_NOSYSTEM", "1")
	t.Setenv("GIT_CONFIG_GLOBAL", filepath.Join(home, "gitconfig"))
	for _, kv := range [][2]string{
		{"user.name", "test"},
		{"user.email", "test@example.com"},
		{"init.defaultBranch", "main"},
	} {
		gitT(t, home, "config", "--global", kv[0], kv[1])
	}
	seed := filepath.Join(home, "seed")
	gitT(t, home, "init", "-q", seed)
	write(t, filepath.Join(seed, "base"), "base")
	gitT(t, seed, "add", "base")
	gitT(t, seed, "commit", "-q", "-m", "base")
	gitT(t, home, "clone", "-q", "--bare", seed, filepath.Join(home, "remote.git"))
	repo := filepath.Join(home, "repo")
	gitT(t, home, "clone", "-q", filepath.Join(home, "remote.git"), repo)
	repo, err := filepath.EvalSymlinks(repo)
	if err != nil {
		t.Fatal(err)
	}
	t.Chdir(repo)
	return repo
}

func gitT(t *testing.T, dir string, args ...string) string {
	t.Helper()
	cmd := exec.Command("git", args...)
	cmd.Dir = dir
	out, err := cmd.CombinedOutput()
	if err != nil {
		t.Fatalf("git %s: %v\n%s", strings.Join(args, " "), err, out)
	}
	return strings.TrimSuffix(string(out), "\n")
}

func write(t *testing.T, name, content string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(name), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(name, []byte(content+"\n"), 0o644); err != nil {
		t.Fatal(err)
	}
}

// placed is where the worktree for branch of the repository fresh made
// belongs: under the data directory, at the repository's path from home.
func placed(repo, branch string) string {
	home, name := filepath.Split(repo)
	return filepath.Join(home, ".local", "share", "worktrees", name, branch)
}

func TestAddCutsANewBranchFromTheRemoteHead(t *testing.T) {
	repo := fresh(t)
	path, err := Add(repo, "feat/x", "", &bytes.Buffer{})
	if err != nil {
		t.Fatal(err)
	}
	if want := placed(repo, "feat/x"); path != want {
		t.Errorf("path = %q, want %q", path, want)
	}
	if got := gitT(t, path, "branch", "--show-current"); got != "feat/x" {
		t.Errorf("branch = %q, want feat/x", got)
	}
	if got, want := gitT(t, path, "rev-parse", "HEAD"), gitT(t, repo, "rev-parse", "origin/HEAD"); got != want {
		t.Errorf("HEAD = %s, want origin/HEAD %s", got, want)
	}
	if got := gitT(t, path, "for-each-ref", "--format=%(upstream)", "refs/heads/feat/x"); got != "" {
		t.Errorf("upstream = %q, want none until the branch is pushed", got)
	}
}

// pushFromSeed commits name to the seed repository the remote was cloned
// from and pushes it to the remote's main, as another person would.
func pushFromSeed(t *testing.T, repo, name string) string {
	t.Helper()
	other := filepath.Join(filepath.Dir(repo), "other")
	if _, err := os.Stat(other); err != nil {
		gitT(t, filepath.Dir(repo), "clone", "-q", filepath.Join(filepath.Dir(repo), "remote.git"), other)
	}
	gitT(t, other, "pull", "-q")
	write(t, filepath.Join(other, name), name)
	gitT(t, other, "add", name)
	gitT(t, other, "commit", "-q", "-m", name)
	gitT(t, other, "push", "-q", "origin", "HEAD:main")
	return gitT(t, other, "rev-parse", "HEAD")
}

func TestAddFetchesBeforeCutting(t *testing.T) {
	repo := fresh(t)
	tip := pushFromSeed(t, repo, "later")
	path, err := Add(repo, "feat/x", "", &bytes.Buffer{})
	if err != nil {
		t.Fatal(err)
	}
	if got := gitT(t, path, "rev-parse", "HEAD"); got != tip {
		t.Errorf("HEAD = %s, want the remote's new tip %s", got, tip)
	}
}

func TestAddWithoutARemoteHeadAsksForABase(t *testing.T) {
	repo := fresh(t)
	gitT(t, repo, "remote", "remove", "origin")
	_, err := Add(repo, "feat/x", "", &bytes.Buffer{})
	if err == nil || !strings.Contains(err.Error(), "--base") {
		t.Errorf("err = %v, want one that names --base", err)
	}
}

func TestAddStartsAtTheBaseGiven(t *testing.T) {
	repo := fresh(t)
	gitT(t, repo, "remote", "remove", "origin")
	write(t, filepath.Join(repo, "local"), "local")
	gitT(t, repo, "add", "local")
	gitT(t, repo, "commit", "-q", "-m", "local")
	path, err := Add(repo, "feat/x", "main", &bytes.Buffer{})
	if err != nil {
		t.Fatal(err)
	}
	if got, want := gitT(t, path, "rev-parse", "HEAD"), gitT(t, repo, "rev-parse", "main"); got != want {
		t.Errorf("HEAD = %s, want main %s", got, want)
	}
}

// Entering the same name again (EnterWorktree, claude -w) finds the
// worktree it made the first time.
func TestAddReturnsTheWorktreeABranchAlreadyHas(t *testing.T) {
	repo := fresh(t)
	first, err := Add(repo, "feat/x", "", &bytes.Buffer{})
	if err != nil {
		t.Fatal(err)
	}
	again, err := Add(first, "feat/x", "", &bytes.Buffer{})
	if err != nil {
		t.Fatal(err)
	}
	if again != first {
		t.Errorf("path = %q, want the existing %q", again, first)
	}
}

func TestAddChecksOutABranchThatExistsLocally(t *testing.T) {
	repo := fresh(t)
	write(t, filepath.Join(repo, "wip"), "wip")
	gitT(t, repo, "add", "wip")
	gitT(t, repo, "commit", "-q", "-m", "wip")
	gitT(t, repo, "branch", "feat/y")
	gitT(t, repo, "reset", "-q", "--hard", "origin/HEAD")
	path, err := Add(repo, "feat/y", "", &bytes.Buffer{})
	if err != nil {
		t.Fatal(err)
	}
	if got, want := gitT(t, path, "rev-parse", "HEAD"), gitT(t, repo, "rev-parse", "feat/y"); got != want {
		t.Errorf("HEAD = %s, want feat/y's own commit %s", got, want)
	}
}

func TestAddTracksABranchThatExistsOnTheRemote(t *testing.T) {
	repo := fresh(t)
	other := filepath.Join(filepath.Dir(repo), "other")
	gitT(t, filepath.Dir(repo), "clone", "-q", filepath.Join(filepath.Dir(repo), "remote.git"), other)
	gitT(t, other, "switch", "-q", "-c", "feat/z")
	write(t, filepath.Join(other, "z"), "z")
	gitT(t, other, "add", "z")
	gitT(t, other, "commit", "-q", "-m", "z")
	gitT(t, other, "push", "-q", "origin", "feat/z")
	path, err := Add(repo, "feat/z", "", &bytes.Buffer{})
	if err != nil {
		t.Fatal(err)
	}
	if got, want := gitT(t, path, "rev-parse", "HEAD"), gitT(t, other, "rev-parse", "HEAD"); got != want {
		t.Errorf("HEAD = %s, want the remote branch's %s", got, want)
	}
	if got := gitT(t, path, "rev-parse", "--abbrev-ref", "@{upstream}"); got != "origin/feat/z" {
		t.Errorf("upstream = %q, want origin/feat/z", got)
	}
}

// .worktreeinclude is Claude Code's own list of gitignored files to carry
// into a new worktree; a WorktreeCreate hook turns Claude's copy off, so Add
// does it. A file is copied only when it matches and is gitignored.
func TestAddCopiesTheIgnoredFilesWorktreeincludeNames(t *testing.T) {
	repo := fresh(t)
	write(t, filepath.Join(repo, ".gitignore"), ".env\nsecret/\nbuild/")
	write(t, filepath.Join(repo, ".worktreeinclude"), ".env\nsecret/\nnotes.txt")
	gitT(t, repo, "add", ".gitignore", ".worktreeinclude")
	gitT(t, repo, "commit", "-q", "-m", "ignore")
	gitT(t, repo, "push", "-q", "origin", "HEAD:main")
	write(t, filepath.Join(repo, ".env"), "TOKEN=x")
	write(t, filepath.Join(repo, "secret", "key"), "key")
	write(t, filepath.Join(repo, "build", "out"), "out")
	write(t, filepath.Join(repo, "notes.txt"), "notes")
	path, err := Add(repo, "feat/x", "", &bytes.Buffer{})
	if err != nil {
		t.Fatal(err)
	}
	for name, want := range map[string]bool{".env": true, "secret/key": true, "build/out": false, "notes.txt": false} {
		_, err := os.Stat(filepath.Join(path, name))
		if got := err == nil; got != want {
			t.Errorf("%s copied = %v, want %v", name, got, want)
		}
	}
}

func exists(path string) bool {
	_, err := os.Stat(path)
	return err == nil
}

func TestRemoveDeletesTheWorktreeAndItsBranch(t *testing.T) {
	repo := fresh(t)
	path, err := Add(repo, "feat/x", "", &bytes.Buffer{})
	if err != nil {
		t.Fatal(err)
	}
	base, err := Remove(repo, "feat/x", false, &bytes.Buffer{})
	if err != nil {
		t.Fatal(err)
	}
	if base != repo {
		t.Errorf("base = %q, want %q", base, repo)
	}
	if exists(path) {
		t.Errorf("%s still exists", path)
	}
	if got := gitT(t, repo, "branch", "--list", "feat/x"); got != "" {
		t.Errorf("branch feat/x still exists: %q", got)
	}
}

func TestRemoveRefusesUncommittedWorkUnlessForced(t *testing.T) {
	repo := fresh(t)
	path, err := Add(repo, "feat/x", "", &bytes.Buffer{})
	if err != nil {
		t.Fatal(err)
	}
	write(t, filepath.Join(path, "draft"), "draft")
	if _, err := Remove(repo, "feat/x", false, &bytes.Buffer{}); err == nil {
		t.Fatal("Remove deleted a worktree with an untracked file")
	}
	if !exists(filepath.Join(path, "draft")) {
		t.Fatal("the refused Remove still deleted the work")
	}
	if _, err := Remove(repo, "feat/x", true, &bytes.Buffer{}); err != nil {
		t.Fatal(err)
	}
	if exists(path) {
		t.Errorf("%s still exists after a forced Remove", path)
	}
}

func TestRemoveRefusesCommitsThatAreNowhereElse(t *testing.T) {
	repo := fresh(t)
	path, err := Add(repo, "feat/x", "", &bytes.Buffer{})
	if err != nil {
		t.Fatal(err)
	}
	write(t, filepath.Join(path, "work"), "work")
	gitT(t, path, "add", "work")
	gitT(t, path, "commit", "-q", "-m", "work")
	if _, err := Remove(repo, "feat/x", false, &bytes.Buffer{}); err == nil {
		t.Fatal("Remove deleted a branch whose commit is on no remote")
	}
	gitT(t, path, "push", "-q", "-u", "origin", "feat/x")
	if _, err := Remove(repo, "feat/x", false, &bytes.Buffer{}); err != nil {
		t.Fatalf("Remove refused a branch its upstream holds: %v", err)
	}
}

func TestRemoveTakesAPathOrTheWorktreeItRunsIn(t *testing.T) {
	repo := fresh(t)
	byPath, err := Add(repo, "feat/x", "", &bytes.Buffer{})
	if err != nil {
		t.Fatal(err)
	}
	inside, err := Add(repo, "feat/y", "", &bytes.Buffer{})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := Remove(repo, byPath, false, &bytes.Buffer{}); err != nil {
		t.Fatalf("Remove by path: %v", err)
	}
	if _, err := Remove(filepath.Join(inside), "", false, &bytes.Buffer{}); err != nil {
		t.Fatalf("Remove from inside: %v", err)
	}
	for _, p := range []string{byPath, inside} {
		if exists(p) {
			t.Errorf("%s still exists", p)
		}
	}
}

func TestRemoveRefusesTheMainWorktreeAndUnknownNames(t *testing.T) {
	repo := fresh(t)
	for _, target := range []string{"", repo, "main", "no/such"} {
		if _, err := Remove(repo, target, true, &bytes.Buffer{}); err == nil {
			t.Errorf("Remove(%q) succeeded, want refused", target)
		}
	}
	if !exists(filepath.Join(repo, "base")) {
		t.Fatal("the main worktree lost its files")
	}
}

func TestPrunableListsTheWorktreesWithNothingToLose(t *testing.T) {
	repo := fresh(t)
	add := func(branch string) string {
		t.Helper()
		path, err := Add(repo, branch, "", &bytes.Buffer{})
		if err != nil {
			t.Fatal(err)
		}
		return path
	}
	commit := func(path, name string) {
		t.Helper()
		write(t, filepath.Join(path, name), name)
		gitT(t, path, "add", name)
		gitT(t, path, "commit", "-q", "-m", name)
	}
	merged := add("feat/merged")
	commit(merged, "merged")
	gitT(t, merged, "push", "-q", "origin", "HEAD:main")
	empty := add("feat/empty")
	commit(add("feat/work"), "work")
	write(t, filepath.Join(add("feat/dirty"), "draft"), "draft")
	gitT(t, repo, "worktree", "lock", add("feat/locked"))

	got, err := Prunable(repo, &bytes.Buffer{})
	if err != nil {
		t.Fatal(err)
	}
	want := []string{empty, merged}
	if strings.Join(got, "\n") != strings.Join(want, "\n") {
		t.Errorf("Prunable = %q, want %q", got, want)
	}
}

func TestRemoveOfADetachedWorktreeNeedsForceAndKeepsBranches(t *testing.T) {
	repo := fresh(t)
	path := repo + "@detached"
	gitT(t, repo, "worktree", "add", "-q", "--detach", path, "origin/HEAD")
	if _, err := Remove(repo, path, false, &bytes.Buffer{}); err == nil {
		t.Fatal("Remove deleted a detached worktree without -f")
	}
	if _, err := Remove(repo, path, true, &bytes.Buffer{}); err != nil {
		t.Fatal(err)
	}
	if exists(path) {
		t.Errorf("%s still exists", path)
	}
	if got := gitT(t, repo, "branch", "--show-current"); got != "main" {
		t.Errorf("main worktree's branch = %q, want main untouched", got)
	}
}

// A worktree sits as deep as its repository and its branch's slashes make
// it; removing it leaves none of those directories empty, and stops at the
// one that holds every worktree.
func TestRemoveLeavesNoEmptyDirectoryUnderTheRoot(t *testing.T) {
	home := filepath.Dir(fresh(t))
	repo := filepath.Join(home, "src", "nested")
	gitT(t, home, "clone", "-q", filepath.Join(home, "remote.git"), repo)
	if _, err := Add(repo, "feat/x", "", &bytes.Buffer{}); err != nil {
		t.Fatal(err)
	}
	keep, err := Add(repo, "fix/y", "", &bytes.Buffer{})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := Remove(repo, "feat/x", false, &bytes.Buffer{}); err != nil {
		t.Fatal(err)
	}
	worktrees := filepath.Join(home, ".local", "share", "worktrees")
	if left := filepath.Join(worktrees, "src", "nested", "feat"); exists(left) {
		t.Errorf("%s is left behind", left)
	}
	if !exists(keep) {
		t.Errorf("%s, a neighbour, was removed", keep)
	}
	if _, err := Remove(repo, "fix/y", false, &bytes.Buffer{}); err != nil {
		t.Fatal(err)
	}
	if left := filepath.Join(worktrees, "src"); exists(left) {
		t.Errorf("%s is left behind", left)
	}
	if !exists(worktrees) {
		t.Errorf("%s, which holds every worktree, was removed", worktrees)
	}
}

// Worktrees made before they had a directory of their own are still beside
// their repository as <repo>@<branch>.
func TestRemoveLeavesNoEmptyDirectoryBesideTheRepository(t *testing.T) {
	repo := fresh(t)
	gitT(t, repo, "worktree", "add", "-q", "--no-track", "-b", "feat/x", repo+"@feat/x", "origin/HEAD")
	if _, err := Remove(repo, "feat/x", false, &bytes.Buffer{}); err != nil {
		t.Fatal(err)
	}
	if exists(repo + "@feat") {
		t.Errorf("%s@feat is left behind", repo)
	}
}

func TestAddFollowsXDGDataHome(t *testing.T) {
	repo := fresh(t)
	data := filepath.Join(filepath.Dir(repo), "data")
	t.Setenv("XDG_DATA_HOME", data)
	path, err := Add(repo, "feat/x", "", &bytes.Buffer{})
	if err != nil {
		t.Fatal(err)
	}
	if want := filepath.Join(data, "worktrees", "repo", "feat", "x"); path != want {
		t.Errorf("path = %q, want %q", path, want)
	}
}

func TestAddPlacesARepositoryOutsideHomeByItsFullPath(t *testing.T) {
	repo := fresh(t)
	home, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	t.Setenv("HOME", home)
	path, err := Add(repo, "feat/x", "", &bytes.Buffer{})
	if err != nil {
		t.Fatal(err)
	}
	if want := filepath.Join(home, ".local", "share", "worktrees", repo, "feat", "x"); path != want {
		t.Errorf("path = %q, want %q", path, want)
	}
}
