# shellcheck shell=bash
# felis-group: keeps a felis window among the sessions of one group.
# A group is the session tag `group:<name>`; a session with no such tag belongs
# to the group of untagged sessions. The window's group is the group of the
# session it shows, so the keymap chords that call this act on
# $FELIS_ORIGIN_SESSION_ID, the session the chord was pressed in.

# A failed roster read inside $(...) must stop the run, not start an untagged session
shopt -s inherit_errexit

# The commands a felis keymap binding runs read their session from here
read_origin() {
	origin=${FELIS_ORIGIN_SESSION_ID:?is not set: run felis-group from a felis keymap binding}
}

# Runs the jq filter $1 over the roster `felis sessions list --format json`
# prints, with these definitions:
#   group          a row's group tag, "" when it has none
#   created        a row's created tag, 0 when it has none
#   origin         the origin's row
#   live           every session but an exited one and the picker's own
#   ring           the live sessions of the origin's group, oldest first
#   neighbour(n)   the id n places from the origin in its ring; nothing when the
#                  origin is alone in its group
#   group_name     a row's group without its prefix, "-" when it has none
#   this_group     the picker lines of the origin's ring: the id, a tab, then
#                  what a person tells the session by (● shown in a window, ○ in
#                  none), commands padded to the longest
#   every_group    the picker lines of every live session, its group's name
#                  first, names and commands padded to the longest
#   other_groups   the menu lines of the groups the origin is not in: the group
#                  tag, a tab, then its name, padded to the longest, and the
#                  directories of its sessions
#   closed_groups  the lines of the groups no window shows, as other_groups
#                  without the tag, the untagged sessions last as "-"
#   latest_wanted  the id of the most recently used session of the group named
#                  $wanted; the roster lists the most recently used first
roster() {
	felis sessions list --format json |
		jq -r --arg origin "${origin:-}" --arg picker "${FELIS_SESSION_ID:-}" --arg home "$HOME" --arg wanted "${wanted:-}" '
    def group: [.tags[] | select(startswith("group:"))][0] // "";
    def created: [.tags[] | select(startswith("created:")) | ltrimstr("created:") | tonumber][0] // 0;
    def origin: .sessions[] | select(.id == $origin);
    def live: .sessions[] | select(.exited != true and .id != $picker);
    def ring: (origin | group) as $group | [live | select(group == $group)] | sort_by(created, .id);
    def neighbour($step): ring | map(.id) | index($origin) as $i
      | if length < 2 then empty else .[($i + $step) % length] end;
    def dir: ([(.cwd // "" | sub("^file://[^/]*"; "")), .spawn_cwd // ""] | map(select(. != ""))[0] // "") as $path
      | if $path == $home then "~" else ($path | split("/") | last // "") end;
    def pad($width): . + " " * ($width - length);
    def widest(f): map(f | length) | max;
    def command: .foreground // "?";
    def summary($commands): "\(if (.attachments | length) == 0 then "○" else "●" end) \(command | pad($commands))  \(dir)  \(.title // "")";
    def group_name: group | ltrimstr("group:") | if . == "" then "-" else . end;
    def this_group: ring | widest(command) as $commands | .[] | "\(.id)\t\(summary($commands))";
    def every_group: [live] | widest(group_name) as $names | widest(command) as $commands
      | sort_by(group, created, .id)[] | "\(.id)\t\(group_name | pad($names))  \(summary($commands))";
    def group_line($names): "\(.[0] | group_name | pad($names))  \(map(dir) | unique | join(" "))";
    def other_groups: (origin | group) as $own | [live | select(group != "" and group != $own)]
      | widest(group_name) as $names
      | group_by(group)[] | "\(.[0] | group)\t\(group_line($names))";
    def closed_groups: [live] | group_by(group) | map(select(all(.[]; (.attachments | length) == 0)))
      | sort_by(.[0] | group == "") | (map(.[0]) | widest(group_name)) as $names
      | .[] | group_line($names);
    def latest_wanted: first(live | select(group_name == $wanted)) | .id;
  '"$1"
}

# The picker lines of the origin's group, or with --all of every group
list() {
	read_origin
	case "${1:-}" in
	--all) roster 'every_group' ;;
	*) roster 'this_group' ;;
	esac
}

# The origin's group tag; nothing for an untagged origin
origin_group() {
	roster 'origin | group | select(. != "")'
}

# A which-key style menu over the lines on stdin, each an id, a tab and the text
# shown: every line gets a jump label, one key picks it and prints its id, and
# any other key closes the menu and prints nothing. Arguments go on to fzf.
menu() {
	local choice status=0
	choice=$(
		fzf --delimiter '\t' --with-nth 2 --no-sort --layout reverse \
			--bind 'load:jump,jump:accept,jump-cancel:abort' "$@"
	) || status=$?
	case $status in
	0) printf '%s' "${choice%%$'\t'*}" ;;
	# 1: nothing matched the query, 130: closed by a key that is no label
	1 | 130) ;;
	*) return "$status" ;;
	esac
}

# Runs in the transient session felis opens over the window for a `run` binding,
# as a menu of the group's sessions. The last line widens the list to every
# group (and back). The preview is the session's screen. The switch moves the
# window off the transient ($FELIS_SESSION_ID), which then ends with the picker.
# AIDEV-NOTE: every group is a line, not a Tab binding: in jump mode fzf spends any non-label key on leaving jump mode, so a bound key took two presses
pick() {
	read_origin
	local group view=group lines prompt choice
	group=$(origin_group)
	group=${group#group:}
	group=${group:--}
	while :; do
		if [ "$view" = all ]; then
			lines="$(list --all)"$'\n@group\t… '"$group"
			prompt="all> "
		else
			lines="$(list)"$'\n@all\t… every group'
			prompt="$group> "
		fi
		choice=$(
			menu --prompt "$prompt" \
				--preview 'felis sessions capture {1} --ansi 2>/dev/null' --preview-window 'right,60%' <<<"$lines"
		)
		case $choice in
		"") exit 0 ;;
		@all) view=all ;;
		@group) view=group ;;
		*) exec felis sessions switch "$choice" ;;
		esac
	done
}

# Runs in the transient over the window like pick: puts the origin into the
# group chosen from a menu of the other groups. The transient then ends and the
# window returns to the origin.
join() {
	read_origin
	local from lines group leave=()
	from=$(origin_group)
	lines=$(
		roster 'other_groups'
		printf '@new\t… new group'
	)
	group=$(menu --prompt "join> " <<<"$lines")
	case $group in
	"") exit 0 ;;
	@new) group=$(fresh_group) ;;
	esac
	[ -z "$from" ] || leave=(--remove "$from")
	felis sessions tag "$origin" "$group" "${leave[@]}"
}

# Before the origin ends: moves the windows on session $1 to the origin's next
# session in its group, or closes them with the group's last session. felis
# would otherwise move them to a neighbour of any group.
move_on() {
	local target
	target=$(roster 'neighbour(1)')
	if [ -n "$target" ]; then
		felis sessions switch --from "$1" "$target"
	else
		felis sessions evict "$1"
	fi
}

# Runs from the exit hook of a felis session's shell, while the shell is still
# alive and its window still on it
leave() {
	origin=${FELIS_SESSION_ID:?is not set: run felis-group leave from the shell of a felis session}
	# The session leaving is the origin here, not a picker to leave off the roster
	unset FELIS_SESSION_ID
	local shown
	shown=$(roster 'origin | select(.attachments | length > 0) | .id')
	[ -n "$shown" ] || exit 0
	move_on "$origin"
}

# Runs in the transient over the window like pick, in place of felis's
# kill_session, which ends the session before its shell's exit hook could move
# the window: asks with a menu of the origin's line, then moves the window off
# the transient and kills the origin.
kill_origin() {
	read_origin
	local transient=${FELIS_SESSION_ID:?is not set: run felis-group kill from a felis keymap binding}
	local choice
	choice=$(roster 'origin | "\(.id)\t\(summary(command | length))"' | menu --prompt "kill> ")
	[ -n "$choice" ] || exit 0
	move_on "$transient"
	felis sessions kill "$origin"
}

# For the menus outside felis: opens a window on the group named $1 as
# closed_groups names it
reopen() {
	wanted=${1:?is missing: the name of a group as felis-group closed prints it}
	local id
	id=$(roster 'latest_wanted')
	if [ -z "$id" ]; then
		echo "felis-group: the group $wanted has no live session" >&2
		exit 1
	fi
	open_window "$id"
}

# Starts a session of the group tag $1 (untagged when empty) in the directory $2
# and prints its id. The created tag orders the group's ring.
spawn() {
	local shell=${FELIS_GROUP_SHELL:?is not set: the shell felis-group starts sessions with}
	local tags=()
	[ -z "$1" ] || tags+=(--tag "$1")
	felis sessions spawn --format json --cwd "$2" "${tags[@]}" --tag "created:${EPOCHREALTIME//[^0-9]/}" -- "$shell" -l |
		jq -r .id
}

# Starts a session in the origin's group and directory and shows it in the window
new_session() {
	read_origin
	local group id
	group=$(origin_group)
	id=$(spawn "$group" "$PWD")
	felis sessions switch --from "$origin" "$id"
}

# Opens a window on the session $1. FELIS_GROUP_APP names the macOS app bundle,
# which is launched through LaunchServices as the Hyper+Q window always was.
open_window() {
	if [ -n "${FELIS_GROUP_APP:-}" ]; then
		exec open -na "$FELIS_GROUP_APP" --args attach "$1"
	fi
	exec felis attach "$1"
}

# A group tag no session carries yet, named by petname (fun-wolf, free-robin)
fresh_group() {
	local used group
	used=$(roster '.sessions[] | group')
	# AIDEV-NOTE: not `while <draw>; <taken>; do`: errexit is off in a loop's condition, so a failed petname would pass as the empty name
	while :; do
		group="group:$(petname --lists small --words 2 --letters 5)"
		grep -qxF "$group" <<<"$used" || break
	done
	printf '%s' "$group"
}

# For the window-manager hotkeys, which know no session: a new group in a new window
new_group() {
	local group id
	group=$(fresh_group)
	id=$(spawn "$group" "$HOME")
	open_window "$id"
}

# Moves the window to the session $1 places from the origin in its group's ring
switch_to_neighbour() {
	read_origin
	local target
	target=$(roster "neighbour($1)")
	[ -n "$target" ] || exit 0
	felis sessions switch --from "$origin" "$target"
}

case "${1:-}" in
next) switch_to_neighbour 1 ;;
previous) switch_to_neighbour -1 ;;
new-session) new_session ;;
new-group) new_group ;;
list) list "${2:-}" ;;
closed) roster 'closed_groups' ;;
reopen) reopen "${2:-}" ;;
pick) pick ;;
join) join ;;
leave) leave ;;
kill) kill_origin ;;
*)
	echo "usage: felis-group next|previous|new-session|new-group|pick|join|kill|leave|list|closed|reopen" >&2
	exit 2
	;;
esac
