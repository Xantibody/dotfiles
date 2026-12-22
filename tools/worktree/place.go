package worktree

import (
	"os"
	"path/filepath"
	"strings"
)

// root returns the directory every worktree is made under, with symlinks
// resolved as git reports paths: worktrees in the user's data directory.
//
// AIDEV-NOTE: not beside the repository, where <base>@<branch> filled the owner's directory, and not in a dot directory under a ghq root either: ghq list walks those too and offers each worktree as a repository
func root() (string, error) {
	data := os.Getenv("XDG_DATA_HOME")
	if data == "" {
		home, err := os.UserHomeDir()
		if err != nil {
			return "", err
		}
		data = filepath.Join(home, ".local", "share")
	}
	dir := filepath.Join(data, "worktrees")
	if err := os.MkdirAll(dir, 0o755); err != nil {
		return "", err
	}
	return filepath.EvalSymlinks(dir)
}

// place returns where the worktree for branch of the repository at base
// goes: base's path from home (from / when it is outside home) under root,
// then the branch. That path is unique on this machine and keeps work and
// private repositories apart, which direnv's per-directory settings rely on.
func place(base, branch string) (string, error) {
	top, err := root()
	if err != nil {
		return "", err
	}
	home, err := os.UserHomeDir()
	if err != nil {
		return "", err
	}
	if home, err = filepath.EvalSymlinks(home); err != nil {
		return "", err
	}
	key, ok := strings.CutPrefix(base, home+string(filepath.Separator))
	if !ok {
		key = base
	}
	return filepath.Join(top, key, filepath.FromSlash(branch)), nil
}
