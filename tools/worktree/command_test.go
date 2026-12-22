package worktree

import (
	"bytes"
	"strings"
	"testing"

	"github.com/Xantibody/dotfiles/tools/internal/cli"
)

// rat runs `rat worktree <args>` the way rat's main does and returns its
// stdout and exit code.
func rat(t *testing.T, args ...string) (string, int) {
	t.Helper()
	var out, errOut bytes.Buffer
	code := cli.Main(cli.Root(Command()), append([]string{"worktree"}, args...), strings.NewReader(""), &out, &errOut)
	if code != 0 {
		t.Logf("stderr: %s", errOut.String())
	}
	return out.String(), code
}

func TestCommandAddPrintsOnlyThePath(t *testing.T) {
	repo := fresh(t)
	out, code := rat(t, "add", "feat/x")
	if code != 0 || out != placed(repo, "feat/x")+"\n" {
		t.Errorf("add = %q (exit %d), want the path alone", out, code)
	}
}

func TestCommandRemovePrintsTheBase(t *testing.T) {
	repo := fresh(t)
	if _, code := rat(t, "add", "feat/x"); code != 0 {
		t.Fatal("add failed")
	}
	out, code := rat(t, "remove", "feat/x")
	if code != 0 || out != repo+"\n" {
		t.Errorf("remove = %q (exit %d), want the main worktree's path", out, code)
	}
}

func TestCommandPruneListsAndRemovesOnlyWithYes(t *testing.T) {
	repo := fresh(t)
	if _, code := rat(t, "add", "feat/x"); code != 0 {
		t.Fatal("add failed")
	}
	out, code := rat(t, "prune")
	if code != 0 || out != placed(repo, "feat/x")+"\n" || !exists(placed(repo, "feat/x")) {
		t.Fatalf("prune = %q (exit %d), want the candidate listed and kept", out, code)
	}
	out, code = rat(t, "prune", "--yes")
	if code != 0 || out != placed(repo, "feat/x")+"\n" || exists(placed(repo, "feat/x")) {
		t.Errorf("prune --yes = %q (exit %d), want the candidate listed and removed", out, code)
	}
}

func TestCommandAddNeedsOneBranch(t *testing.T) {
	fresh(t)
	if _, code := rat(t, "add"); code != 2 {
		t.Errorf("add with no branch exited %d, want the usage error 2", code)
	}
}
