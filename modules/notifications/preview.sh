#!/usr/bin/env bash
# notifications preview: who sent it, when and how it ended, then its text

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# notifications::preview <ID@TIME>
notifications::preview() {
  local json kv=()
  [[ -n "${1:-}" ]] || return 0
  fzx::require pv
  json="$(notifications::one "$1")"
  [[ -n "$json" ]] || return 0
  # shellcheck disable=SC2016,SC2119
  mapfile -t kv < <(command jq -r "$NOTIFICATIONS_JQ"'
    (.summary // "" | plain | if . == "" then "(no title)" else . end), (.received | strflocaltime("%F %T")),
    "program", .app,
    "urgency", (if .urgency == "normal" then "" else .urgency end),
    "state", (.state // ""),
    "ended", (if .closed then .closed + (if .closed_at then " after \(.closed_at - .received | if . < 60 then "\(floor)s" elif . < 3600 then "\(. / 60 | floor)m" else "\(. / 3600 | floor)h" end)" else "" end) else "" end),
    "times", (if (.duplicates // 1) > 1 then .duplicates else "" end),
    "buttons", ((.action_labels // {}) | if type == "object" then [.[]] else . end | map(tostring) | join(", ")),
    "rules", ((.rules // []) | join(", "))
    | tostring | flat' <<< "$json" | fzx::glyphs_plain)
  fzx::pv_title "${kv[0]}" "${kv[1]}"
  fzx::pv_kv "${kv[@]:2}"
  printf '\n'
  # text from anywhere: no escape in it reaches the terminal
  command jq -r "$NOTIFICATIONS_JQ"'.body // "" | plain' <<< "$json" | LC_ALL=C tr -d '\000-\010\013-\037\177' | LC_ALL=C sed 's/\xc2[\x80-\x9f]//g'
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" notifications
  notifications::preview "$@"
}
