#!/usr/bin/env bash
#
# Four rows: where the session is (project or directory, branch, PR), which
# model runs it and how full its context is, then how much of its limits
# Claude and Codex have each spent.

# One jq pass, one value per line, read back in the same order.
{
	read -r dir
	read -r model
	read -r effort
	read -r fast
	read -r ctx_pct
	read -r h5_pct
	read -r h5_reset
	read -r d7_pct
	read -r d7_reset
	read -r pr_number
	read -r pr_url
	read -r pr_state
} < <(jq -r '
  .workspace.current_dir // .cwd // "",
  .model.display_name // "",
  .effort.level // "",
  .fast_mode // false,
  .context_window.used_percentage // 0,
  .rate_limits.five_hour.used_percentage // "",
  .rate_limits.five_hour.resets_at // "",
  .rate_limits.seven_day.used_percentage // "",
  .rate_limits.seven_day.resets_at // "",
  .pr.number // "",
  .pr.url // "",
  .pr.review_state // ""
')

RESET=$'\033[0m'
DIM=$'\033[2m'
# Bright black, not dim: dim washes out on a light background.
MUTED=$'\033[90m'
SEP=" ${DIM}│${RESET} "

usage_color() {
	if [ "$1" -ge 90 ]; then
		printf '\033[31m'
	elif [ "$1" -ge 70 ]; then
		printf '\033[33m'
	else
		printf '\033[32m'
	fi
}

time_left() {
	local left=$(($1 - $(date +%s)))
	if [ "$left" -ge 86400 ]; then
		printf '%dd%dh' $((left / 86400)) $((left % 86400 / 3600))
	elif [ "$left" -ge 3600 ]; then
		printf '%dh%dm' $((left / 3600)) $((left % 3600 / 60))
	elif [ "$left" -gt 0 ]; then
		printf '%dm' $((left / 60))
	fi
}

# A five-cell bar, so both windows fit on one row.
meter() {
	local label=$1 pct=$2 bar="" i filled
	filled=$(((pct + 10) / 20))
	for ((i = 0; i < 5; i++)); do
		if [ "$i" -lt "$filled" ]; then bar+="▓"; else bar+="░"; fi
	done
	printf '%s %s%s %2d%%%s' "$label" "$(usage_color "$pct")" "$bar" "$pct" "$RESET"
}

# One window: its bar, then the time until it resets. Prints nothing for a
# window the agent did not report: the five-hour one is not on every plan.
rate_limit() {
	local label=$1 pct=$2 reset=$3
	[ -n "$pct" ] || return
	pct=$(printf '%.0f' "$pct")
	meter "$label" "$pct"
	if [ -n "$reset" ]; then
		local left
		left=$(time_left "$reset")
		[ -n "$left" ] && printf ' %s󰔟 %s%s' "$MUTED" "$left" "$RESET"
	fi
}

# One agent's row: its name, the weekly window, the five-hour one. The weekly
# one comes first because every plan has it, so it lines up between agents.
limits_row() {
	local name=$1 week five
	week=$(rate_limit 󰨳 "$2" "$3")
	five=$(rate_limit 󱑏 "$4" "$5")
	[ -n "$week$five" ] || return 0
	printf '%-6s %s%s%s\n' "$name" "$week" "${week:+${five:+$SEP}}" "$five"
}

# The limits Codex last wrote to its session logs, one value per line in the
# order limits_row takes them. A week of logs is enough: no window is longer.
# AIDEV-NOTE: sorted by the timestamp each record opens with, not by file: Codex touches old logs, so the newest file may hold the oldest numbers
codex_limits() {
	find "$HOME/.codex/sessions" -name "rollout-*.jsonl" -mtime -7 \
		-exec grep -hF '"limit_id":"codex"' {} + 2>/dev/null |
		LC_ALL=C sort | tail -n 1 |
		jq -r '
      [.payload.rate_limits | .primary, .secondary | values]
      | (map(select(.window_minutes > 1440)) | first),
        (map(select(.window_minutes <= 1440)) | first)
      | if .resets_at and .resets_at <= now then 0, "" else .used_percent // "", .resets_at // "" end
    '
}

# --- Row 1: where -------------------------------------------------------

# A worktree's own directory is named after its branch, not its repository, so
# inside git the name comes from the .git every worktree of the repo shares.
common=$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
if [ -n "$common" ]; then
	project=${common%/.git}
	project=${project##*/}
else
	project=${dir##*/}
fi
where="󰉋 ${project}"

branch=$(git -C "$dir" branch --show-current 2>/dev/null)
if [ -z "$branch" ]; then
	# Detached HEAD, or not a repository at all (then this is empty too).
	branch=$(git -C "$dir" rev-parse --short HEAD 2>/dev/null)
fi
# md-source_branch, escaped: an editor or a tool may drop a raw glyph.
[ -n "$branch" ] && where+="  "$'\U000F062C'" ${branch}"

if [ -n "$pr_number" ]; then
	case "$pr_state" in
	approved) pr_color=$'\033[32m' ;;
	changes_requested) pr_color=$'\033[31m' ;;
	pending) pr_color=$'\033[33m' ;;
	*) pr_color=$DIM ;;
	esac
	# OSC 8 makes the number clickable in terminals that support hyperlinks.
	# md-source_pull
	where+="  ${pr_color}"$'\U000F04C2 \033]8;;'"${pr_url}"$'\033\\'"#${pr_number}"$'\033]8;;\033\\'"${RESET}"
fi

# --- Row 2: model and context ------------------------------------------

usage="󰚩 ${model}"
[ -n "$effort" ] && usage+=" ${DIM}·${RESET} ${effort}"
[ "$fast" = "true" ] && usage+=$' \033[33m󱐋\033[0m'

# AIDEV-NOTE: used_percentage counts against the auto-compact window since 2.1.336, so the red band starts just before compaction; total_input_tokens / context_window_size, its old meaning, reads about 37% when a 1M model compacts near 400K
ctx_pct=$(printf '%.0f' "$ctx_pct")
usage+="  󰧑 $(usage_color "$ctx_pct")${ctx_pct}%${RESET}"

printf '%s\n%s\n' "$where" "$usage"

# --- Rows 3 and 4: what each agent has left ----------------------------

limits_row Claude "$d7_pct" "$d7_reset" "$h5_pct" "$h5_reset"

mapfile -t codex < <(codex_limits)
limits_row Codex "${codex[@]}"
