#!/usr/bin/env bash
# notifications source: rows "ID@TIME<TAB>display<TAB>short text", from `notifyd ctl history|list --json`.
# Updates of one notification share notifyd's id (every song of a player): each is a row, told apart by when it came.

# notifications::json <history|open>: notifyd's notifications, or why there are none
notifications::json() {
  command -v notifyd > /dev/null || { printf 'notifications: notifyd is not installed (it keeps the history)\n' >&2; return 2; }
  if [[ "$1" == open ]]; then
    { command notifyd ctl list --json && command notifyd ctl list --hidden --json; } | command jq -s 'add | unique_by([.id, .received])'
    return "${PIPESTATUS[0]}"
  fi
  command notifyd ctl history --json -n 0
}

# jq: a row's id; pango markup as plain text; one line of a text
# shellcheck disable=SC2016  # jq's, not the shell's
NOTIFICATIONS_JQ='
  def key: "\(.id)@\(.received)";
  def plain: gsub("<br */?>"; "\n") | gsub("</?[a-zA-Z][^<>]*>"; "") | gsub("&lt;"; "<") | gsub("&gt;"; ">") | gsub("&quot;"; "\"")
    | gsub("&(apos|#39);"; "\u0027") | gsub("&amp;"; "&");
  def flat: gsub("^\\s+|\\s+$"; "") | gsub("\\s*\\n\\s*"; " ↵ ") | gsub("[\u0000-\u001f\u007f-\u009f]+"; " ");
  # a closing bracket ends an address, unless it opened in it (as clipboard has it)
  def link: "https?://(?:\\([^\\s<>\"\\x27`()]*\\)|\\[[^\\s<>\"\\x27`\\[\\]]*\\]|\\{[^\\s<>\"\\x27`{}]*\\}|[^\\s<>\"\\x27`)\\]}])+";
'

# notifications::one <ID@TIME>: that notification's JSON, from the mode's list
notifications::one() {
  notifications::json "${FZX_MODE:-history}" | command jq -c --arg k "$1" "$NOTIFICATIONS_JQ"'.[] | select(key == $k)'
}

# notifications::text <ID@TIME>: its title and text, plain
notifications::text() {
  # shellcheck disable=SC2016
  notifications::one "$1" | command jq -r "$NOTIFICATIONS_JQ"'[.summary, .body] | map(select(. != null and . != "") | plain) | join("\n")'
}

notifications::_rows() {
  local now
  printf -v now '%(%s)T' -1
  fzx::require header
  fzx::header_print 1 "$([[ "${FZX_SORT:-recent}" == app ]] && echo PROGRAM || echo AGE)" AGE 4 1 PROGRAM 16 0 ENDED 9 0 TITLE 0 0
  # shellcheck disable=SC2016,SC2119  # jq's; whole lines: the ids have no glyphs
  notifications::json "$1" | command jq -r --arg sort "${FZX_SORT:-recent}" "$NOTIFICATIONS_JQ"'
      sort_by(-.received) | (if $sort == "app" then sort_by(.app | ascii_downcase) else . end)[]
      | [key, (.received | floor), (.app | flat), (.state // .closed // ""), .urgency, (.summary // "" | plain | flat), (.body // "" | plain | flat)]
      | map(tostring) | join("\u001f")' |
    fzx::glyphs_plain |
    LC_ALL=C.UTF-8 awk -F'\037' -v now="$now" -v plain="${NO_COLOR:+x}" -v low="${FZX_COLORS[notifications_low]:-}" \
      -v normal="${FZX_COLORS[notifications_normal]:-}" -v critical="${FZX_COLORS[notifications_critical]:-}" \
      -v d="${FZX_COLORS[notifications_dim]:-38;5;244}" "$FZX_AWK_AGE$FZX_AWK_CELLS"'
      function c(code, s) { return code == "" || plain != "" || s == "" ? s : "\033[" code "m" s "\033[0m" }
      { printf "%s\t%s %s %s %s%s\t%s\n", $1, c(d, sprintf("%4s", age_short(now - $2))),
          c($5 == "critical" ? critical : $5 == "low" ? low : normal, cell_pad($3, 16)), c(d, cell_pad($4, 9)), $6,
          c(d, ($7 == "" ? "" : "  " $7)), substr($3 ": " $6, 1, 60) }'
  return "${PIPESTATUS[0]}"
}

notifications::source() {
  command -v jq > /dev/null || { printf 'notifications: jq is not installed\n' >&2; return 2; }
  local mode="${FZX_MODE:-history}"
  case "$mode" in
    history | open)
      notifications::_rows "$mode" | fzx::or_note -h "${FZX_SORT_HEADER:-0}" 1 "$([[ "$mode" == open ]] && echo "no notification is open" || echo "no notifications kept")"
      return "${PIPESTATUS[0]}"
      ;;
    *)
      printf 'notifications: unknown mode: %s\n' "$mode" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" notifications
  notifications::source "$@"
}
