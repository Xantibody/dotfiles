# statusline.sh fed the JSON Claude Code pipes to it; these read the first row,
# where the session is, against repositories the test makes.

setup() {
  script="${STATUSLINE_SCRIPT:-$BATS_TEST_DIRNAME/statusline.sh}"

  # The user's own git config (hooks, signing) must not reach the test's commits.
  export HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$HOME"
  export GIT_CONFIG_NOSYSTEM=1
  # Nor a repository that happens to hold the temporary directory.
  export GIT_CEILING_DIRECTORIES="$BATS_TEST_TMPDIR"
  export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com
  export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com

  branch_glyph=$'\U000F062C'
}

# The row statusline.sh prints for a session whose directory is $1
# AIDEV-NOTE: "$BASH", not bash from PATH: the build sandbox's PATH bash leaves $'\U...' unexpanded
where() {
  jq -cn --arg dir "$1" '{workspace: {current_dir: $dir}}' | "$BASH" "$script" | head -n 1
}

# Fails, printing both rows, unless the row for directory $1 is $2
expect_where() {
  local got
  got=$(where "$1")
  if [ "$got" != "$2" ]; then
    printf 'expected: %q\n     got: %q\n' "$2" "$got"
    return 1
  fi
}

# A repository at $1 with one commit on main
repo() {
  git init -q -b main "$1"
  git -C "$1" commit -q --allow-empty -m init
}

@test "a directory outside git shows its own name" {
  mkdir "$BATS_TEST_TMPDIR/notes"

  expect_where "$BATS_TEST_TMPDIR/notes" "󰉋 notes"
}

@test "a repository shows its name and branch" {
  repo "$BATS_TEST_TMPDIR/app"

  expect_where "$BATS_TEST_TMPDIR/app" "󰉋 app  $branch_glyph main"
}

@test "a worktree beside its repository shows the repository's name" {
  repo "$BATS_TEST_TMPDIR/app"
  mkdir "$BATS_TEST_TMPDIR/app@fix"
  git -C "$BATS_TEST_TMPDIR/app" worktree add -q -b fix/login "$BATS_TEST_TMPDIR/app@fix/login"

  expect_where "$BATS_TEST_TMPDIR/app@fix/login" "󰉋 app  $branch_glyph fix/login"
}

@test "a directory inside a repository shows the repository's name" {
  repo "$BATS_TEST_TMPDIR/app"
  mkdir -p "$BATS_TEST_TMPDIR/app/src/login"

  expect_where "$BATS_TEST_TMPDIR/app/src/login" "󰉋 app  $branch_glyph main"
}
