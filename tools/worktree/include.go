package worktree

import (
	"bytes"
	"errors"
	"io"
	"io/fs"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
)

// copyIncluded copies into path the files of base that base's
// .worktreeinclude names and git ignores, as Claude Code does for the
// worktrees it makes itself. A file already in path is left as it is.
func copyIncluded(base, path string, stderr io.Writer) error {
	list := filepath.Join(base, ".worktreeinclude")
	if _, err := os.Stat(list); errors.Is(err, fs.ErrNotExist) {
		return nil
	}
	out, err := git(base, stderr, "ls-files", "-z", "--others", "--ignored", "--exclude-from="+list)
	if err != nil {
		return err
	}
	matched := strings.TrimSuffix(out, "\x00")
	if matched == "" {
		return nil
	}
	ignored, err := gitIgnored(base, matched)
	if err != nil {
		return err
	}
	for _, name := range ignored {
		if err := copyFile(filepath.Join(base, name), filepath.Join(path, name)); err != nil {
			return fail("copy %s from .worktreeinclude: %v", name, err)
		}
	}
	return nil
}

// gitIgnored returns the names in names (NUL-separated, relative to base)
// that base's ignore rules match.
func gitIgnored(base, names string) ([]string, error) {
	var out, errOut bytes.Buffer
	cmd := exec.Command("git", "check-ignore", "-z", "--stdin")
	cmd.Dir = base
	cmd.Stdin = strings.NewReader(names + "\x00")
	cmd.Stdout = &out
	cmd.Stderr = &errOut
	err := cmd.Run()
	// AIDEV-NOTE: check-ignore exits 1 when none of the names is ignored, which is an answer, not a failure
	if exit := (*exec.ExitError)(nil); errors.As(err, &exit) && exit.ExitCode() == 1 {
		return nil, nil
	}
	if err != nil {
		return nil, fail("git check-ignore: %v: %s", err, strings.TrimSpace(errOut.String()))
	}
	return strings.Split(strings.TrimSuffix(out.String(), "\x00"), "\x00"), nil
}

// copyFile copies the file or symlink src to dst, making dst's directory,
// unless dst already exists.
func copyFile(src, dst string) error {
	if _, err := os.Lstat(dst); err == nil {
		return nil
	}
	info, err := os.Lstat(src)
	if err != nil {
		return err
	}
	if err := os.MkdirAll(filepath.Dir(dst), 0o755); err != nil {
		return err
	}
	if info.Mode()&fs.ModeSymlink != 0 {
		target, err := os.Readlink(src)
		if err != nil {
			return err
		}
		return os.Symlink(target, dst)
	}
	in, err := os.Open(src)
	if err != nil {
		return err
	}
	defer in.Close()
	out, err := os.OpenFile(dst, os.O_WRONLY|os.O_CREATE|os.O_EXCL, info.Mode().Perm())
	if err != nil {
		return err
	}
	if _, err := io.Copy(out, in); err != nil {
		out.Close()
		return err
	}
	return out.Close()
}
