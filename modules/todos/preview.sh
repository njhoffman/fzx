#!/usr/bin/env bash
# todos preview: todo-fzf's card. The section, the item's state, priority, category, due date, how long ago it
# was added and last changed (from the updated sort's cache, when it has one), its title
# and file:line, then its details (the text after the title, continuation lines joined into paragraphs) as
# markdown (lib/render.sh: FZX_PREVIEW_VIEWERS, nvcat, bat, plain).
# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"
# shellcheck source=../../lib/render.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/render.sh"

# todos::preview <id>: id is "file\x1fstart line\x1ftitle"
todos::preview() {
  local file start _title row end section title due over prio cat isdone wip added doneat updated width md rule
  IFS=$'\x1f' read -r file start _title <<< "${1:-}"
  [[ -f "$file" && "$start" =~ ^[0-9]+$ ]] || return 0
  # the done toggle on: completed items parse too
  # \x1f-separated: read merges runs of tabs, which drops empty fields (an item without a due date)
  row="$(FZX_TOGGLES="done" todos::parse "$file" | awk -F'\t' -v OFS=$'\x1f' -v n="$start" '$1 == n { $1 = $1; print }')"
  [[ -n "$row" ]] || { printf 'the item at %s:%s is gone (reload with %s)\n' "$file" "$start" "${FZX_KEYS[reload_hard]:-ctrl-r}"; return 0; }
  IFS=$'\x1f' read -r start end section title due over prio cat isdone wip added doneat <<< "$row"
  width="${FZF_PREVIEW_COLUMNS:-80}"
  local R=$'\e[0m' DIM=$'\e[2m' B=$'\e[1m' mark
  local P1=$'\e['"${FZX_COLORS[todos_p1]:-1;31}m" P2=$'\e['"${FZX_COLORS[todos_p2]:-38;5;255}m"
  local OVER=$'\e['"${FZX_COLORS[todos_overdue]:-1;31}m" DUE=$'\e['"${FZX_COLORS[todos_due]:-38;5;255}m"
  local DONE=$'\e['"${FZX_COLORS[todos_completed]:-32}m"
  # the category in the list's color for it
  local CAT=$'\e['"${FZX_COLORS[todos_category_${cat:-_}]:-${FZX_COLORS[todos_category]:-36}}m"
  [[ -n "${NO_COLOR:+x}" ]] && R="" DIM="" B="" P1="" P2="" OVER="" DUE="" DONE="" CAT=""
  case "$prio" in 1) mark="${P1}● P1 high${R}" ;; 3) mark="${DIM}○ P3 low${R}" ;; *) mark="${P2}● P2 normal${R}" ;; esac
  printf '%s%s%s\n' "$DIM" "$section" "$R"
  if ((isdone)) && todos::unpushed "$file" "$title"; then
    printf '\e[%sm%s%s finished, not pushed%s\n' "${FZX_COLORS[todos_unpushed]:-38;5;78}" "${FZX_TODOS_UNPUSHED_ICON:-●}" "$R" \
      "${doneat:+ ($doneat)}"
  elif ((isdone)); then
    printf '%s☑%s completed%s\n' "$DONE" "$R" "${doneat:+ $doneat}"
  elif ((wip)); then
    # who has it: the claiming Claude Code session (todo-claims), and whether it still runs
    local claim session epoch state now="" who=""
    claim="$(todos::claims "$file" | TODOS_TITLE="$title" awk -F'\t' '$2 == ENVIRON["TODOS_TITLE"] { print; exit }')"
    if [[ -n "$claim" ]]; then
      IFS=$'\t' read -r _ _ session _ epoch state now <<< "$claim"
      who=" by Claude session ${session:0:8}"
      [[ "$epoch" =~ ^[0-9]+$ ]] && who+=", since $(date -d "@$epoch" '+%b %-d %H:%M')"
    fi
    if [[ "$state" == stale ]]; then
      local wk
      fzx::require keys
      fzx::action_hint action wip wk alt-s
      printf '\e[%sm%s%s left behind%s (the session is gone: %s gives it back)\n' \
        "${FZX_COLORS[todos_stale]:-2;38;5;221}" "${FZX_TODOS_STALE_ICON:-◌}" "$R" "$who" "$wk"
    elif [[ "$now" == active ]]; then
      printf '\e[%sm%s%s in progress%s\n' "${FZX_COLORS[todos_active]:-1;38;5;214}" "${FZX_TODOS_ACTIVE_ICON:-▶}" "$R" "$who"
    elif [[ -n "$claim" ]]; then
      printf '\e[%sm%s%s queued%s (its session is on another item first)\n' "${FZX_COLORS[todos_wip]:-38;5;221}" \
        "${FZX_TODOS_WIP_ICON:-◐}" "$R" "$who"
    else
      printf '\e[%sm%s%s in progress%s\n' "${FZX_COLORS[todos_wip]:-38;5;221}" "${FZX_TODOS_WIP_ICON:-◐}" "$R" "$who"
    fi
  else
    printf '☐ incomplete\n'
  fi
  printf '%s   %s%s%s' "$mark" "$CAT" "${cat:-uncategorized}" "$R"
  if [[ -n "$due" ]]; then
    if ((over)); then printf '   %sdue %s OVERDUE%s' "$OVER" "$due" "$R"; else printf '   %sdue %s%s' "$DUE" "$due" "$R"; fi
  fi
  # the day it was written down, and its last change when the updated sort has the file's times, as time ago,
  # each in its own muted color (FZX_COLORS[todos_added], [todos_updated])
  local now ago day
  now="$(todos::now)"
  if [[ "$added" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] && day="$(date -d "$added" +%s 2> /dev/null)"; then
    # a day, not a time: today is today, then whole days from midnight to midnight
    day=$((($(date -d "$(date -d "@$now" +%F)" +%s) - day) / 86400))
    if ((day <= 0)); then ago=today; else todos::ago $((day * 86400)) ago; fi
    printf '   \e[%smadded %s%s' "${FZX_COLORS[todos_added]:-38;5;110}" "$ago" "$R"
  fi
  todos::item_updated "$file" "$start" "$end" updated
  if [[ "$updated" =~ ^[1-9][0-9]*$ ]]; then
    todos::ago $((now - updated)) ago
    printf '   \e[%smupdated %s%s' "${FZX_COLORS[todos_updated]:-38;5;180}" "$ago" "$R"
  fi
  printf '\n%s%s%s   %s%s:%s%s\n' "$B" "$title" "$R" "$DIM" "${file/#$HOME/\~}" "$start" "$R"
  printf -v rule '%*s' "$width" ''
  printf '%s%s%s\n' "$DIM" "${rule// /─}" "$R"
  md="$(sed -n "${start},${end}p" "$file" | awk '
    NR == 1 {
      sub(/^- \[[ xX~]\] /, ""); sub(/^\*\*[^*]+\*\* */, "")
      gsub(/\(p[123]\) */, ""); gsub(/\(due [0-9-]+\) */, ""); gsub(/\(added [0-9-]+\) */, ""); gsub(/\(done [0-9-]+[ 0-9:]*\) */, ""); gsub(/\[[a-z][a-z0-9-]*\] */, ""); sub(/^: */, "")
      if ($0 ~ /[^ ]/) { printf "%s", $0; prev = $0 }
      next
    }
    {
      sub(/^  /, "")
      if ($0 ~ /^[ \t]*([-*+]|[0-9]+\.) / || $0 ~ /^[ \t]*$/ || prev ~ /^[ \t]*$/) { printf "%s%s", (NR > 1 ? "\n" : ""), $0 }
      else { sub(/^[ \t]+/, ""); printf " %s", $0 }
      prev = $0
    }
    END { print "" }')"
  if [[ "$md" != *[![:space:]]* ]]; then
    printf '%s(no details)%s\n' "$DIM" "$R"
  else
    printf '%s\n' "$md" | fzx::render_markdown --width "$width"
  fi
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  # shellcheck source=../../lib/core.sh
  declare -F fzx::require > /dev/null || source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" todos
  todos::preview "$@"
}
