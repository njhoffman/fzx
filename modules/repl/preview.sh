#!/usr/bin/env bash
# repl preview: the filter (the query) run over the input as it is typed, its output, then its errors in red;
# sh only shows what alt-e last ran, and says when the query has changed since

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# repl::preview <query> <input>
repl::preview() {
  local q="${1-}" in="${2-}" mode="${FZX_MODE:-jq}" err rc=0 ran="" e=$'\e['"${FZX_COLORS[repl_error]:-38;5;203}m" d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m'
  local color=1
  [[ -n "${NO_COLOR:+x}" ]] && color=0 e="" d="" r=""
  if [[ -z "$in" || ! -r "$in" ]]; then
    printf '%sno input: fzx repl:%s FILE, or cmd | fzx -m repl:%s%s\n' "$d" "$mode" "$mode" "$r"
    return 0
  fi
  if [[ "$mode" == sh ]]; then
    local out="${FZX_SESSION_DIR:-}/repl-sh.out"
    [[ -n "${FZX_SESSION_DIR:-}" && -f "$out" ]] && ran="$(< "${out%.out}.query")"
    if [[ -z "$ran" ]]; then
      printf '%s%s runs the pipeline over the input (never as you type)%s\n' "$d" "${FZX_KEYS[repl.run]:-alt-e}" "$r"
      return 0
    fi
    [[ "$ran" == "$q" ]] || printf '%sran: %s  (%s runs the query)%s\n' "$d" "$ran" "${FZX_KEYS[repl.run]:-alt-e}" "$r"
    command cat -- "$out"
    return 0
  fi
  fzx::mktemp err || return 0
  # a filter can run for ever, and fzf keeps all it prints: both bounded. --foreground: fzf still stops it on the next key
  local REPL_LIMIT=(timeout --foreground "${FZX_REPL_TIMEOUT:-10}")
  repl::run "$mode" "$q" "$in" "$color" 2> "$err" | repl::capped
  rc="${PIPESTATUS[0]}"
  # (141: cut, the cap closed its output)
  if ((rc == 141)); then
    rc=0
  elif ((rc == 124)); then
    printf '%sstopped after %s seconds (FZX_REPL_TIMEOUT)%s\n' "$e" "${FZX_REPL_TIMEOUT:-10}" "$r"
  elif [[ -s "$err" ]]; then
    printf '%s' "$e"
    command cat -- "$err"
    printf '%s' "$r"
  elif ((rc)); then
    printf '%sexit %s%s\n' "$e" "$rc" "$r"
  fi
  rm -f -- "$err"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" repl
  repl::preview "$@"
}
