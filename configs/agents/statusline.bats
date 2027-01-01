# statusline.sh fed the JSON Claude Code pipes to it: the first row, where the
# session is, against repositories the test makes, then the rows below it.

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

# The rows statusline.sh prints for the JSON $1, colours included
rows() {
  "$BASH" "$script" <<<"$1"
}

# The same rows without colours
plain() {
  rows "$1" | sed $'s/\033\\[[0-9;]*m//g'
}

# Seconds since the epoch, $1 days, $2 hours and $3 minutes from now, with
# half a minute to spare for the script to start
from_now() {
  echo $(($(date +%s) + $1 * 86400 + $2 * 3600 + $3 * 60 + 30))
}

# Appends to the Codex session log $1 a record written at $2 that holds the
# rate limits $3
codex_log() {
  local log="$HOME/.codex/sessions/2027/01/01/rollout-$1.jsonl"
  mkdir -p "${log%/*}"
  jq -cn --arg at "$2" --argjson limits "$3" '{
    timestamp: $at, type: "event_msg",
    payload: {type: "token_count", rate_limits: ({limit_id: "codex"} + $limits)}
  }' >>"$log"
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

@test "the context is a percentage in the colour of its usage, without a bar" {
  run rows '{"model": {"display_name": "Opus"}, "context_window": {"used_percentage": 72.4}}'

  [ "${lines[1]}" = $'󰚩 Opus  󰧑 \033[33m72%\033[0m' ]
}

@test "Claude's limits have a row of their own, the weekly one first" {
  run plain '{"rate_limits": {
    "five_hour": {"used_percentage": 12, "resets_at": '"$(from_now 0 3 20)"'},
    "seven_day": {"used_percentage": 58, "resets_at": '"$(from_now 4 2 0)"'}
  }}'

  [ "${lines[2]}" = "Claude 󰨳 ▓▓▓░░ 58% 󰔟 4d2h │ 󱑏 ▓░░░░ 12% 󰔟 3h20m" ]
}

@test "a plan without a five-hour limit shows the weekly one alone" {
  run plain '{"rate_limits": {"seven_day": {"used_percentage": 58, "resets_at": '"$(from_now 4 2 0)"'}}}'

  [ "${lines[2]}" = "Claude 󰨳 ▓▓▓░░ 58% 󰔟 4d2h" ]
}

@test "a session without limits has no row for them" {
  run rows '{"model": {"display_name": "Opus"}}'

  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 2 ]
}

@test "Codex's limits have a row under Claude's, lined up with it" {
  codex_log a 2027-01-01T10:00:00.000Z '{"secondary": null, "primary":
    {"used_percent": 1.0, "window_minutes": 10080, "resets_at": '"$(from_now 5 3 0)"'}}'

  run plain '{"rate_limits": {"seven_day": {"used_percentage": 58, "resets_at": '"$(from_now 4 2 0)"'}}}'

  [ "${lines[2]}" = "Claude 󰨳 ▓▓▓░░ 58% 󰔟 4d2h" ]
  [ "${lines[3]}" = "Codex  󰨳 ░░░░░  1% 󰔟 5d3h" ]
}

@test "the record Codex wrote last wins, whichever log holds it" {
  local newer older reset
  reset=$(from_now 5 3 0)
  # Both ways round, since the order find lists the logs in is not ours
  for newer in a b; do
    [ "$newer" = a ] && older=b || older=a
    export HOME="$BATS_TEST_TMPDIR/home-$newer"
    codex_log $newer 2027-01-01T10:00:00.000Z '{"primary":
      {"used_percent": 40, "window_minutes": 10080, "resets_at": '"$reset"'}}'
    codex_log $older 2026-12-30T10:00:00.000Z '{"primary":
      {"used_percent": 20, "window_minutes": 10080, "resets_at": '"$reset"'}}'

    run plain '{}'

    [ "${lines[2]}" = "Codex  󰨳 ▓▓░░░ 40% 󰔟 5d3h" ]
  done
}

@test "a Codex plan with a five-hour limit shows it after the weekly one" {
  codex_log a 2027-01-01T10:00:00.000Z '{
    "primary": {"used_percent": 12, "window_minutes": 300, "resets_at": '"$(from_now 0 3 20)"'},
    "secondary": {"used_percent": 34, "window_minutes": 10080, "resets_at": '"$(from_now 5 3 0)"'}}'

  run plain '{}'

  [ "${lines[2]}" = "Codex  󰨳 ▓▓░░░ 34% 󰔟 5d3h │ 󱑏 ▓░░░░ 12% 󰔟 3h20m" ]
}

@test "a Codex window that has reset since the record counts as unused" {
  codex_log a 2027-01-01T10:00:00.000Z '{"primary":
    {"used_percent": 80, "window_minutes": 10080, "resets_at": '"$(from_now 0 -1 0)"'}}'

  run plain '{}'

  [ "${lines[2]}" = "Codex  󰨳 ░░░░░  0%" ]
}

@test "a limit Codex keeps for another model is not taken for the plan's" {
  codex_log a 2027-01-01T10:00:00.000Z '{"primary":
    {"used_percent": 40, "window_minutes": 10080, "resets_at": '"$(from_now 5 3 0)"'}}'
  codex_log b 2027-01-01T11:00:00.000Z '{"limit_id": "codex_other", "primary":
    {"used_percent": 90, "window_minutes": 10080, "resets_at": '"$(from_now 5 3 0)"'}}'

  run plain '{}'

  [ "${lines[2]}" = "Codex  󰨳 ▓▓░░░ 40% 󰔟 5d3h" ]
}
