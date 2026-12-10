package deny

import "testing"

func TestCheckDeniesPushToMain(t *testing.T) {
	for _, cmd := range []string{
		"git push origin main",
		"git push -u origin main",
		"git push origin HEAD:main",
		"git push origin +main",
		"git push origin feat:refs/heads/main",
		"git push origin main:feat",
		"git push origin feat/x main",
		"git -C . push origin main",
		"git -c push.default=current push origin main",
		"bash -c 'git push origin main'",
		"env X=1 git push origin main",
		"rtk git push origin main",
	} {
		if checkCommand(cmd) == "" {
			t.Errorf("checkCommand(%q) allowed, want denied", cmd)
		}
	}
}

func TestCheckAllowsPushToABranch(t *testing.T) {
	for _, cmd := range []string{
		"git push origin feat/x",
		"git push -u origin feat/x",
		"git -C dir push -u origin fix/y",
		"git push origin HEAD:feat/x",
		"git push origin v1.2.0",
		"git push origin feat/maintenance",
		"git push origin domain-fix",
	} {
		if reason := checkCommand(cmd); reason != "" {
			t.Errorf("checkCommand(%q) denied with %q, want allowed", cmd, reason)
		}
	}
}

// A push whose destination branch is not in its text may go to main: bare
// git push follows push.default and the upstream, HEAD is whatever is
// checked out, and an expansion is known only when it runs.
func TestCheckDeniesPushWithoutABranch(t *testing.T) {
	for _, cmd := range []string{
		"git push",
		"git push origin",
		"git push -u origin",
		"git push origin HEAD",
		"git push -u origin HEAD",
		"git push origin +HEAD",
		"git push origin @",
		"git -C dir push",
		"bash -c 'git push'",
		"git push origin $(git branch --show-current)",
		"git push origin \"$branch\"",
		"git push origin `git branch --show-current`",
		"git push origin HEAD:$target",
	} {
		if checkCommand(cmd) == "" {
			t.Errorf("checkCommand(%q) allowed, want denied", cmd)
		}
	}
}

// Only the options whose effect on the destination is known pass; --all,
// --mirror and --tags push refs the command does not name, and --no-verify
// skips the repository's pre-push hook.
func TestCheckDeniesPushOptionsOutsideTheList(t *testing.T) {
	for _, cmd := range []string{
		"git push --all origin",
		"git push --mirror origin",
		"git push --tags origin feat/x",
		"git push --no-verify origin feat/x",
		"git push --repo=origin feat/x",
		"git push --receive-pack=x origin feat/x",
		"git push -uz origin feat/x",
	} {
		if checkCommand(cmd) == "" {
			t.Errorf("checkCommand(%q) allowed, want denied", cmd)
		}
	}
}

func TestCheckAllowsPushOptionsOnTheList(t *testing.T) {
	for _, cmd := range []string{
		"git push --set-upstream origin feat/x",
		"git push -f origin feat/x",
		"git push -uf origin feat/x",
		"git push --force-with-lease origin feat/x",
		"git push --force-with-lease=feat/x:abc123 --force-if-includes origin feat/x",
		"git push -o ci.skip origin feat/x",
		"git push --push-option=ci.skip origin feat/x",
		"git push --dry-run origin feat/x",
		"git push -d origin feat/x",
		"git push --delete origin feat/x",
		"git push -q --progress origin feat/x",
		"git push origin -- feat/x",
	} {
		if reason := checkCommand(cmd); reason != "" {
			t.Errorf("checkCommand(%q) denied with %q, want allowed", cmd, reason)
		}
	}
}
