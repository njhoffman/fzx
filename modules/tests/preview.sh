#!/usr/bin/env bash
# tests preview: a run is `test-progress show RUN` (command, root, tmux pane, counts, failures in full, slowest
# tests, log); a failing test is its name, file and every message line (from the run's events.jsonl)

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

tests::preview() {
  local id="${1:-}" dir n cmd b=$'\e[1m' d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m'
  [[ -n "$id" ]] || return 0
  [[ -n "${NO_COLOR:+x}" ]] && b="" d="" r=""
  dir="${id%%$'\x1f'*}"
  if [[ "$id" == *$'\x1f'* ]]; then
    n="${id#*$'\x1f'}"
    command jq -r --argjson n "$n" --arg b "$b" --arg d "$d" --arg r "$r" '
      if .t == "result" and .n == $n then "\($b)✗ \(.name)\($r)\n\($d)\(.file // "")\($r)\n"
      elif .t == "message" and .n == $n then .text
      else empty end' -- "$dir/events.jsonl" 2> /dev/null
    printf '\n%s%s%s\n' "$d" "$(fzx::tilde "$dir")" "$r"
    return 0
  fi
  cmd="$(tests::cmd)" || { printf 'test-progress is not installed\n'; return 0; }
  "$cmd" show -- "$dir" 2>&1
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" tests
  tests::preview "$@"
}
