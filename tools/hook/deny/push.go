package deny

import (
	"fmt"
	"slices"
	"strings"
)

const (
	mainReason       = "rat hook deny: a push to main is left to the user. Push a branch of its own (git push -u origin <branch>) and open a PR, or report the commit and let the user push."
	branchlessReason = "rat hook deny: name the remote and the branch, as in git push -u origin <branch>. A push whose destination is not in the command (no refspec, HEAD, or a $ expansion) may go to main."
	optionReason     = "rat hook deny: git push %s is refused; only -u, -f, --force-with-lease, --force-if-includes, -d, -n, -q, -v, --progress and -o pass, since their effect on the destination is known. Push one named branch without it."
)

// pushFlags are git push's long options that leave the destination to the
// refspecs; pushShort are the short ones, which may be clustered (-uf).
var (
	pushFlags = []string{
		"--set-upstream", "--force", "--force-with-lease", "--force-if-includes",
		"--delete", "--dry-run", "--quiet", "--verbose", "--progress", "--no-progress",
	}
	pushShort = "ufdnqv"
	// pushWithArg take the next word as their value.
	pushWithArg = []string{"-o", "--push-option"}
	// pushWithValue take their value after =.
	pushWithValue = []string{"--force-with-lease=", "--push-option="}
)

// checkPush returns why a git push with args (the words after push) is
// refused, or "" when it may run. It passes only an option on the lists
// above and a refspec that names its branch, which is not main.
func checkPush(args []string) string {
	var words []string
	for i := 0; i < len(args); i++ {
		switch a := args[i]; {
		case a == "--":
			words = append(words, args[i+1:]...)
			i = len(args)
		case slices.Contains(pushWithArg, a):
			i++
		case knownPushOption(a):
		case strings.HasPrefix(a, "-"):
			return fmt.Sprintf(optionReason, a)
		default:
			words = append(words, a)
		}
	}
	if len(words) < 2 {
		return branchlessReason
	}
	refspecs := words[1:]
	if slices.ContainsFunc(refspecs, namesMain) {
		return mainReason
	}
	if slices.ContainsFunc(refspecs, hidesBranch) {
		return branchlessReason
	}
	return ""
}

// knownPushOption reports whether a is an option on the lists, with its
// value when it carries one (-oci.skip, --push-option=ci.skip).
func knownPushOption(a string) bool {
	switch {
	case slices.Contains(pushFlags, a):
		return true
	case slices.ContainsFunc(pushWithValue, func(p string) bool { return strings.HasPrefix(a, p) }):
		return true
	case strings.HasPrefix(a, "-o") && len(a) > 2:
		return true
	case len(a) > 1 && a[0] == '-' && a[1] != '-':
		return strings.Trim(a[1:], pushShort) == ""
	}
	return false
}

// namesMain reports whether a refspec has main on either side of its colon,
// as main, +main or refs/heads/main.
func namesMain(refspec string) bool {
	for side := range strings.SplitSeq(strings.TrimPrefix(refspec, "+"), ":") {
		if strings.TrimPrefix(side, "refs/heads/") == "main" {
			return true
		}
	}
	return false
}

// hidesBranch reports whether the branch a refspec pushes to is not in its
// text: HEAD or @ with no destination after a colon, or an expansion.
func hidesBranch(refspec string) bool {
	if strings.ContainsAny(refspec, "$`") {
		return true
	}
	_, dst, found := strings.Cut(strings.TrimPrefix(refspec, "+"), ":")
	if !found {
		dst = strings.TrimPrefix(refspec, "+")
	}
	return dst == "HEAD" || dst == "@"
}
