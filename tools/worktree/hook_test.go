package worktree

import (
	"bytes"
	"encoding/json"
	"strings"
	"testing"

	"github.com/Xantibody/dotfiles/tools/internal/cli"
)

// hook runs `rat hook <name>` with input as its JSON on stdin and returns
// its stdout and exit code.
func hook(t *testing.T, name string, input map[string]string) (string, int) {
	t.Helper()
	body, err := json.Marshal(input)
	if err != nil {
		t.Fatal(err)
	}
	var out, errOut bytes.Buffer
	root := cli.Root(CreateHook(), RemoveHook())
	root.Use = "hook"
	code := cli.Main(root, []string{name}, bytes.NewReader(body), &out, &errOut)
	if code != 0 {
		t.Logf("stderr: %s", errOut.String())
	}
	return out.String(), code
}

// Claude Code takes the last line the WorktreeCreate hook prints as the
// worktree's path.
func TestCreateHookPrintsThePathOfTheWorktreeForName(t *testing.T) {
	repo := fresh(t)
	out, code := hook(t, "worktree-create", map[string]string{"hook_event_name": "WorktreeCreate", "cwd": repo, "name": "feat/x"})
	if code != 0 || out != placed(repo, "feat/x")+"\n" {
		t.Errorf("worktree-create = %q (exit %d), want the path alone", out, code)
	}
}

func TestCreateHookRefusesAnEmptyName(t *testing.T) {
	repo := fresh(t)
	if _, code := hook(t, "worktree-create", map[string]string{"cwd": repo}); code == 0 {
		t.Error("worktree-create with no name succeeded")
	}
}

func TestRemoveHookRemovesOnlyWhatLosesNothing(t *testing.T) {
	repo := fresh(t)
	path, err := Add(repo, "feat/x", "", &bytes.Buffer{})
	if err != nil {
		t.Fatal(err)
	}
	write(t, path+"/draft", "draft")
	if _, code := hook(t, "worktree-remove", map[string]string{"cwd": repo, "worktree_path": path}); code == 0 || !exists(path) {
		t.Fatalf("worktree-remove deleted a worktree with work in it (exit %d)", code)
	}
	gitT(t, path, "clean", "-q", "-f")
	if _, code := hook(t, "worktree-remove", map[string]string{"cwd": path, "worktree_path": path}); code != 0 || exists(path) {
		t.Errorf("worktree-remove kept a clean worktree (exit %d)", code)
	}
	if got := gitT(t, repo, "branch", "--list", "feat/x"); strings.TrimSpace(got) != "" {
		t.Errorf("branch feat/x still exists: %q", got)
	}
}
