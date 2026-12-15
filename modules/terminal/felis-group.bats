# felis-group.sh against a stand-in felis: the stand-in answers `sessions list` from
# a roster written by the test, answers `sessions spawn` with the id `new`, and
# records every call but the listing, so a test reads back what was created and
# which window was moved where.

setup() {
  script="${FELIS_GROUP_SCRIPT:-$BATS_TEST_DIRNAME/felis-group.sh}"
  roster="$BATS_TEST_TMPDIR/roster.json"
  calls="$BATS_TEST_TMPDIR/calls"
  : >"$calls"

  bin="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$bin"
  cat >"$bin/felis" <<EOF
#!$BASH
if [ "\$1 \$2" = "sessions list" ]; then
  exec cat "$roster"
fi
echo "felis \$*" >>"$calls"
if [ "\$1 \$2" = "sessions spawn" ]; then
  echo '{"id":"new"}'
fi
EOF
  chmod +x "$bin/felis"
  PATH="$bin:$PATH"

  export FELIS_GROUP_SHELL=/test/fish
  cd "$BATS_TEST_TMPDIR"
}

# One roster row: session <id> [tag...]
session() {
  local id=$1
  shift
  jq -cn --arg id "$id" '{id: $id, short_id: $id, tags: $ARGS.positional, attachments: []}' --args "$@"
}

# Collects the session rows on stdin into the roster `sessions list --format json` prints
roster() {
  jq -s '{sessions: .}' >"$roster"
}

felis_group() {
  run bash -euo pipefail "$script" "$@"
}

@test "next leaves the window alone when its group holds only the origin" {
  {
    session a group:fox created:1
    session b group:owl created:2
  } | roster

  FELIS_ORIGIN_SESSION_ID=a felis_group next

  [ "$status" -eq 0 ]
  [ ! -s "$calls" ]
}

@test "next moves the window to the group's next session by creation order" {
  {
    session c group:fox created:3
    session a group:fox created:1
    session x group:owl created:2
    session b group:fox created:2
  } | roster

  FELIS_ORIGIN_SESSION_ID=a felis_group next

  [ "$status" -eq 0 ]
  [ "$(cat "$calls")" = "felis sessions switch --from a b" ]
}

@test "next wraps from the group's newest session to its oldest" {
  {
    session a group:fox created:1
    session b group:fox created:2
  } | roster

  FELIS_ORIGIN_SESSION_ID=b felis_group next

  [ "$(cat "$calls")" = "felis sessions switch --from b a" ]
}

@test "previous wraps from the group's oldest session to its newest" {
  {
    session a group:fox created:1
    session b group:fox created:2
    session c group:fox created:3
  } | roster

  FELIS_ORIGIN_SESSION_ID=a felis_group previous

  [ "$status" -eq 0 ]
  [ "$(cat "$calls")" = "felis sessions switch --from a c" ]
}

@test "next skips a session whose shell has exited" {
  {
    session a group:fox created:1
    jq -cn '{id: "b", short_id: "b", tags: ["group:fox", "created:2"], attachments: [], exited: true}'
    session c group:fox created:3
  } | roster

  FELIS_ORIGIN_SESSION_ID=a felis_group next

  [ "$(cat "$calls")" = "felis sessions switch --from a c" ]
}

@test "an untagged origin cycles among the untagged sessions" {
  {
    session a
    session b group:fox created:1
    session c
  } | roster

  FELIS_ORIGIN_SESSION_ID=a felis_group next

  [ "$(cat "$calls")" = "felis sessions switch --from a c" ]
}

@test "a chord's command run outside a felis keymap binding names the missing variable" {
  session a | roster

  felis_group next

  [ "$status" -ne 0 ]
  [[ "$output" == *FELIS_ORIGIN_SESSION_ID* ]]
}

@test "new-session starts a session of the origin's group in its directory and shows it in the window" {
  session a group:fox created:1 | roster

  FELIS_ORIGIN_SESSION_ID=a felis_group new-session

  [ "$status" -eq 0 ]
  [[ "$(sed -n 1p "$calls")" =~ ^"felis sessions spawn --format json --cwd $BATS_TEST_TMPDIR --tag group:fox --tag created:"[0-9]+" -- /test/fish -l"$ ]]
  [ "$(sed -n 2p "$calls")" = "felis sessions switch --from a new" ]
}

@test "new-session from an untagged origin starts an untagged session" {
  session a | roster

  FELIS_ORIGIN_SESSION_ID=a felis_group new-session

  [[ "$(sed -n 1p "$calls")" =~ ^"felis sessions spawn --format json --cwd $BATS_TEST_TMPDIR --tag created:"[0-9]+" -- /test/fish -l"$ ]]
}

@test "new-session starts nothing when the roster cannot be read" {
  rm -f "$roster"

  FELIS_ORIGIN_SESSION_ID=a felis_group new-session

  [ "$status" -ne 0 ]
  [ ! -s "$calls" ]
}

# The stand-in petname prints the names on stdin, one per call
names() {
  cat >"$BATS_TEST_TMPDIR/names"
  cat >"$bin/petname" <<PETNAME
#!$BASH
echo "petname \$*" >>"$BATS_TEST_TMPDIR/petname-calls"
n=\$(( \$(cat "$BATS_TEST_TMPDIR/petname-count" 2>/dev/null || echo 0) + 1 ))
echo "\$n" >"$BATS_TEST_TMPDIR/petname-count"
sed -n "\${n}p" "$BATS_TEST_TMPDIR/names"
PETNAME
  chmod +x "$bin/petname"
}

@test "new-group starts a session of a group named afresh in the home directory and opens a window on it" {
  session a group:fun-wolf created:1 | roster
  printf '%s\n' fun-wolf free-robin | names

  felis_group new-group

  [ "$status" -eq 0 ]
  [[ "$(sed -n 1p "$calls")" =~ ^"felis sessions spawn --format json --cwd $HOME --tag group:free-robin --tag created:"[0-9]+" -- /test/fish -l"$ ]]
  [ "$(sed -n 2p "$calls")" = "felis attach new" ]
  [ "$(sed -n 1p "$BATS_TEST_TMPDIR/petname-calls")" = "petname --lists small --words 2 --letters 5" ]
}

@test "new-group opens the window through the app bundle when one is named" {
  session a group:fun-wolf created:1 | roster
  echo free-robin | names
  printf '#!%s\necho "open $*" >>"%s"\n' "$BASH" "$calls" >"$bin/open"
  chmod +x "$bin/open"

  FELIS_GROUP_APP=/test/felis.app felis_group new-group

  [ "$(sed -n 2p "$calls")" = "open -na /test/felis.app --args attach new" ]
}

# Sets fields on the session row on stdin: session a | with '{title: "x"}'
with() {
  jq -c ". + $1"
}

@test "list shows the origin's group by creation order, one line per session after its id and a tab, commands padded to the longest shown" {
  {
    session b group:fox created:2 | with '{foreground: "claude", cwd: "file://host/src/dotfiles", title: "edit", attachments: [{}]}'
    session x group:owl created:1 | with '{foreground: "lazygit", cwd: "file://host/src/x", title: "top"}'
    session a group:fox created:1 | with "{foreground: \"fish\", cwd: \"file://host$HOME\", title: \"shell\"}"
  } | roster

  FELIS_ORIGIN_SESSION_ID=a felis_group list

  [ "$status" -eq 0 ]
  [ "${lines[0]}" = $'a\t○ fish    ~  shell' ]
  [ "${lines[1]}" = $'b\t● claude  dotfiles  edit' ]
  [ "${#lines[@]}" -eq 2 ]
}

@test "list --all shows every group's sessions under its group name, names and commands padded to the longest shown, leaving out the picker's own session" {
  {
    session c group:robin created:1 | with '{foreground: "lazygit", cwd: "file://host/src/c", title: "top"}'
    session b group:fox created:2 | with '{foreground: "nvim", cwd: "file://host/src/b", title: "edit"}'
    session t | with '{foreground: "felis-group", cwd: "file://host/src/t", title: "picker"}'
    session u | with '{foreground: "fish", cwd: "file://host/src/u", title: "loose"}'
    session a group:fox created:1 | with '{foreground: "fish", cwd: "file://host/src/a", title: "shell"}'
  } | roster

  FELIS_ORIGIN_SESSION_ID=a FELIS_SESSION_ID=t felis_group list --all

  [ "$status" -eq 0 ]
  [ "${lines[0]}" = $'u\t-      ○ fish     u  loose' ]
  [ "${lines[1]}" = $'a\tfox    ○ fish     a  shell' ]
  [ "${lines[2]}" = $'b\tfox    ○ nvim     b  edit' ]
  [ "${lines[3]}" = $'c\trobin  ○ lazygit  c  top' ]
  [ "${#lines[@]}" -eq 4 ]
}

# The stand-in fzf picks, on its nth call, the first line of its input that
# starts with the nth argument given here; with no argument left it is closed
# with Esc. Each call's input is kept in fzf-input-<n>.
choose() {
  printf '%s\n' "$@" >"$BATS_TEST_TMPDIR/choices"
  cat >"$bin/fzf" <<FZF
#!$BASH
n=\$(( \$(cat "$BATS_TEST_TMPDIR/fzf-count" 2>/dev/null || echo 0) + 1 ))
echo "\$n" >"$BATS_TEST_TMPDIR/fzf-count"
cat >"$BATS_TEST_TMPDIR/fzf-input-\$n"
prefix=\$(sed -n "\${n}p" "$BATS_TEST_TMPDIR/choices")
[ -n "\$prefix" ] || exit 130
grep -m1 "^\$prefix" "$BATS_TEST_TMPDIR/fzf-input-\$n"
FZF
  chmod +x "$bin/fzf"
}

@test "pick moves the window to the session chosen from its group's list" {
  {
    session a group:fox created:1
    session b group:fox created:2
  } | roster
  choose $'b\t'

  FELIS_ORIGIN_SESSION_ID=a FELIS_SESSION_ID=t felis_group pick

  [ "$status" -eq 0 ]
  [ "$(cat "$calls")" = "felis sessions switch b" ]
}

@test "pick offers every group as the last entry and switches from that list" {
  {
    session a group:fox created:1
    session x group:owl created:1
  } | roster
  choose '@all' $'x\t'

  FELIS_ORIGIN_SESSION_ID=a FELIS_SESSION_ID=t felis_group pick

  [ "$status" -eq 0 ]
  [ "$(tail -n1 "$BATS_TEST_TMPDIR/fzf-input-1")" = $'@all\t… every group' ]
  [ "$(tail -n1 "$BATS_TEST_TMPDIR/fzf-input-2")" = $'@group\t… fox' ]
  [ "$(cat "$calls")" = "felis sessions switch x" ]
}

@test "pick leaves the window alone when the picker is closed" {
  session a group:fox created:1 | roster
  choose

  FELIS_ORIGIN_SESSION_ID=a FELIS_SESSION_ID=t felis_group pick

  [ "$status" -eq 0 ]
  [ ! -s "$calls" ]
}

@test "list names a session that reported no directory or title by the directory it was started in" {
  session a group:fox created:1 | with '{foreground: "sleep", cwd: null, spawn_cwd: "/src/blog", title: null}' | roster

  FELIS_ORIGIN_SESSION_ID=a felis_group list

  [ "$output" = $'a\t○ sleep  blog  ' ]
}

@test "join puts an untagged session into the group chosen from the menu" {
  {
    session a
    session x group:owl created:1
  } | roster
  choose $'group:owl\t'

  FELIS_ORIGIN_SESSION_ID=a FELIS_SESSION_ID=t felis_group join

  [ "$status" -eq 0 ]
  [ "$(cat "$calls")" = "felis sessions tag a group:owl" ]
}

@test "join moves a session out of its group into the one chosen" {
  {
    session a group:fox created:1
    session x group:owl created:1
  } | roster
  choose $'group:owl\t'

  FELIS_ORIGIN_SESSION_ID=a FELIS_SESSION_ID=t felis_group join

  [ "$status" -eq 0 ]
  [ "$(cat "$calls")" = "felis sessions tag a group:owl --remove group:fox" ]
}

@test "join puts the session into a group named afresh when the menu's last line is chosen" {
  {
    session a group:fox created:1
    session x group:fun-wolf created:1
  } | roster
  names <<<$'fun-wolf\nfree-robin'
  choose '@new'

  FELIS_ORIGIN_SESSION_ID=a FELIS_SESSION_ID=t felis_group join

  [ "$status" -eq 0 ]
  [ "$(tail -n1 "$BATS_TEST_TMPDIR/fzf-input-1")" = $'@new\t… new group' ]
  [ "$(cat "$calls")" = "felis sessions tag a group:free-robin --remove group:fox" ]
}

@test "join offers each other group once by name, with its sessions' directories" {
  {
    session a group:fox created:1 | with '{cwd: "file://host/src/a"}'
    session y group:robin created:2 | with '{cwd: "file://host/src/blog"}'
    session t | with '{cwd: "file://host/src/t"}'
    session x group:owl created:1 | with '{cwd: "file://host/src/x"}'
    session u | with '{cwd: "file://host/src/u"}'
    session z group:robin created:1 | with '{cwd: "file://host/src/api"}'
  } | roster
  choose

  FELIS_ORIGIN_SESSION_ID=a FELIS_SESSION_ID=t felis_group join

  [ "$status" -eq 0 ]
  [ "$(cat "$BATS_TEST_TMPDIR/fzf-input-1")" = $'group:owl\towl    x\ngroup:robin\trobin  api blog\n@new\t… new group' ]
}

@test "join leaves the session where it is when the menu is closed" {
  {
    session a group:fox created:1
    session x group:owl created:1
  } | roster
  choose

  FELIS_ORIGIN_SESSION_ID=a FELIS_SESSION_ID=t felis_group join

  [ "$status" -eq 0 ]
  [ ! -s "$calls" ]
}

@test "join offers a new group alone when no other group has a session" {
  {
    session a group:fox created:1
    session u
  } | roster
  choose

  FELIS_ORIGIN_SESSION_ID=a FELIS_SESSION_ID=t felis_group join

  [ "$status" -eq 0 ]
  [ "$(cat "$BATS_TEST_TMPDIR/fzf-input-1")" = $'@new\t… new group' ]
}

@test "leave closes the window of its group's last session" {
  {
    session a group:fox created:1 | with '{attachments: [{}]}'
    session x group:owl created:1
  } | roster

  FELIS_SESSION_ID=a felis_group leave

  [ "$status" -eq 0 ]
  [ "$(cat "$calls")" = "felis sessions evict a" ]
}

@test "leave moves the window on to its group's next session" {
  {
    session b group:fox created:2
    session x group:owl created:3
    session a group:fox created:1 | with '{attachments: [{}]}'
  } | roster

  FELIS_SESSION_ID=a felis_group leave

  [ "$status" -eq 0 ]
  [ "$(cat "$calls")" = "felis sessions switch --from a b" ]
}

@test "leave does nothing for a session no window shows" {
  {
    session a group:fox created:1
    session b group:fox created:2
  } | roster

  FELIS_SESSION_ID=a felis_group leave

  [ "$status" -eq 0 ]
  [ ! -s "$calls" ]
}

@test "kill asks first, moves the window on to its group's next session, then kills the session" {
  {
    session a group:fox created:1 | with '{foreground: "fish", cwd: "file://host/src/a", title: "shell"}'
    session b group:fox created:2
  } | roster
  choose $'a\t'

  FELIS_ORIGIN_SESSION_ID=a FELIS_SESSION_ID=t felis_group kill

  [ "$status" -eq 0 ]
  [ "$(cat "$BATS_TEST_TMPDIR/fzf-input-1")" = $'a\t○ fish  a  shell' ]
  [ "$(cat "$calls")" = $'felis sessions switch --from t b\nfelis sessions kill a' ]
}

@test "kill closes the window when it kills its group's last session" {
  {
    session a group:fox created:1
    session x group:owl created:1
  } | roster
  choose $'a\t'

  FELIS_ORIGIN_SESSION_ID=a FELIS_SESSION_ID=t felis_group kill

  [ "$status" -eq 0 ]
  [ "$(cat "$calls")" = $'felis sessions evict t\nfelis sessions kill a' ]
}

@test "kill leaves the session alone when the menu is closed" {
  {
    session a group:fox created:1
    session b group:fox created:2
  } | roster
  choose

  FELIS_ORIGIN_SESSION_ID=a FELIS_SESSION_ID=t felis_group kill

  [ "$status" -eq 0 ]
  [ ! -s "$calls" ]
}

@test "closed lists the groups no window shows, by name with their directories, the untagged ones last" {
  {
    session u | with '{cwd: "file://host/src/loose"}'
    session a group:fox created:1 | with '{attachments: [{}], cwd: "file://host/src/a"}'
    session b group:fox created:2 | with '{cwd: "file://host/src/b"}'
    session y group:robin created:2 | with '{cwd: "file://host/src/blog"}'
    session x group:owl created:1 | with '{cwd: "file://host/src/x"}'
    session z group:robin created:1 | with '{cwd: "file://host/src/api"}'
  } | roster

  felis_group closed

  [ "$status" -eq 0 ]
  [ "$output" = $'owl    x\nrobin  api blog\n-      loose' ]
}

@test "reopen opens a window on the most recently used session of the named group" {
  {
    session x group:owl created:1
    session b group:fox created:2
    session a group:fox created:1
  } | roster

  felis_group reopen fox

  [ "$status" -eq 0 ]
  [ "$(cat "$calls")" = "felis attach b" ]
}

@test "reopen names the group and opens nothing when it has no live session" {
  session x group:owl created:1 | roster

  felis_group reopen fox

  [ "$status" -eq 1 ]
  [[ "$output" == *"fox"* ]]
  [ ! -s "$calls" ]
}

@test "reopen opens the untagged sessions by the name -" {
  {
    session x group:owl created:1
    session u
  } | roster

  felis_group reopen -

  [ "$status" -eq 0 ]
  [ "$(cat "$calls")" = "felis attach u" ]
}
