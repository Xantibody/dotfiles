package deny

import (
	"bytes"
	"encoding/json"
	"strings"
	"testing"
)

func TestCheckDenies(t *testing.T) {
	for _, cmd := range []string{
		"rtk proxy rm -fr x",
		"env FOO=1 rm -fr x",
		"FOO=1 rm -fr x",
		"command rm -fr x",
		"sudo -u me rm -fr x",
		"timeout 30 rm -fr x",
		"git commit -m x && rm -fr x",
		"true; rm -fr x",
		"echo $(rm -fr x)",
		"(cd sub && rm -fr x)",
		"bash -c 'rm -fr x'",
		"sh -ec \"rm -fr x\"",
		"eval rm -fr x",
		"bash --norc -c 'rm -fr x'",
		"bash -o pipefail -c 'rm -fr x'",
		"bash -O extglob -c 'rm -rf x'",
		"bash -eo pipefail -c 'rm -fr x'",
		"bash -c -o pipefail 'rm -fr x'",
		"bash --rcfile x -c 'rm -fr x'",
		"env -S 'rm -fr x'",
		"env -S'rm -fr x'",
		"env --split-string='rm -fr x'",
		"env -S rm -fr x",
		"rat verify-gate run -- rm -fr x",
		"rat verify-gate run rm -rf dir",
		"rm -rf dir",
		"rm -fr dir",
		"rm -Rf dir",
		"rm -r -f dir",
		"rm -f -r dir",
		"rm -rfv dir",
		"rm --recursive --force dir",
		"rm -r --force dir",
		"/bin/rm -fr dir",
		"rtk rm -fr dir",
		"find . -name x | xargs rm -rf",
		"xargs -I {} rm -fr {}",
		"nice -n 10 rm -rf dir",
		"git -C /nonexistent status; rm -fr x",
		"rm \"-fr\" dir",
		"env FOO=$x rm -fr x",
		"\"$HOME/bin/rm\" -fr x",
	} {
		if checkCommand(cmd) == "" {
			t.Errorf("checkCommand(%q) allowed, want denied", cmd)
		}
	}
}

func TestCheckAllows(t *testing.T) {
	for _, cmd := range []string{
		"",
		"git status",
		"git -C dir log --oneline",
		"git commit -m 'do not git push yet'",
		"git log --grep push",
		"git -c push.default=simple status",
		"echo git push",
		"echo 'rm -rf /'",
		"rm file",
		"rm -f file",
		"rm -r dir",
		"rm -- -rf",
		"grep -r -f patterns .",
		"gh pr view",
		"git $sub",
		"rtk git status",
		"bash -o pipefail script.sh",
		"bash --norc -c 'git status'",
		"env -S 'git status'",
		"env -u PATH git status",
		"rat verify-gate run -- nix fmt",
		"rat verify-gate commit-msg .git/COMMIT_EDITMSG",
	} {
		if reason := checkCommand(cmd); reason != "" {
			t.Errorf("checkCommand(%q) denied with %q, want allowed", cmd, reason)
		}
	}
}

// A command the parser rejects still gets checked, split on the shell's
// separators, so broken quoting is not a way around the hook.
func TestCheckFallsBackOnParseError(t *testing.T) {
	for _, cmd := range []string{
		"rm -fr x 'unterminated",
		"echo ok; rm -fr dir 'unterminated",
		"FOO=1 rm -fr x 'unterminated",
		"git -C x push origin main 'unterminated",
	} {
		if checkCommand(cmd) == "" {
			t.Errorf("checkCommand(%q) allowed, want denied", cmd)
		}
	}
}

func TestRunWritesDenyDecision(t *testing.T) {
	in := strings.NewReader(`{"tool_name":"Bash","tool_input":{"command":"rm -fr /nonexistent"}}`)
	var out bytes.Buffer
	if err := run(in, &out); err != nil {
		t.Fatal(err)
	}
	var got struct {
		HookSpecificOutput struct {
			HookEventName            string `json:"hookEventName"`
			PermissionDecision       string `json:"permissionDecision"`
			PermissionDecisionReason string `json:"permissionDecisionReason"`
		} `json:"hookSpecificOutput"`
	}
	if err := json.Unmarshal(out.Bytes(), &got); err != nil {
		t.Fatalf("output %q is not JSON: %v", out.String(), err)
	}
	h := got.HookSpecificOutput
	if h.HookEventName != "PreToolUse" || h.PermissionDecision != "deny" || h.PermissionDecisionReason == "" {
		t.Errorf("got %+v, want a PreToolUse deny with a reason", h)
	}
}

func TestRunStaysSilentWhenAllowed(t *testing.T) {
	in := strings.NewReader(`{"tool_name":"Bash","tool_input":{"command":"git status"}}`)
	var out bytes.Buffer
	if err := run(in, &out); err != nil {
		t.Fatal(err)
	}
	if out.Len() != 0 {
		t.Errorf("output %q, want none", out.String())
	}
}

func TestRunRejectsBadInput(t *testing.T) {
	if err := run(strings.NewReader("not json"), &bytes.Buffer{}); err == nil {
		t.Error("run accepted input that is not JSON")
	}
}
