#!/usr/bin/env bash
# repl actions: result (the filter's output), command (the command line that runs it); transforms: run (sh: the
# pipeline over the input, kept for the preview), path (jq and yq: the focused path into the query)

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# repl::action <result|command> <query> <input> [file]: file is the input as the command line names it (empty
# for piped input, which the command reads on stdin)
repl::action() {
  local action="${1:-}" q="${2-}" in="${3-}" file="${4-}" mode="${FZX_MODE:-jq}"
  case "$action" in
    result)
      [[ -n "$in" && -r "$in" ]] || {
        printf 'repl: no input\n' >&2
        return 1
      }
      repl::run "$mode" "$q" "$in" 0
      ;;
    command) repl::command "$mode" "$q" "$file" ;;
    *)
      printf 'repl: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac
}

# repl::transform <run|path> args...: fzf actions on stdout
repl::transform() {
  local name="${1:-}"
  shift
  case "$name" in
    run)
      # run <query> <input>: sh's pipeline over the input, its output (and errors) kept in the session
      local q="${1-}" in="${2-}" out="${FZX_SESSION_DIR:-}/repl-sh.out"
      [[ -n "${FZX_SESSION_DIR:-}" && -n "$in" && -r "$in" ]] || return 0
      local REPL_LIMIT=(timeout "${FZX_REPL_RUN_TIMEOUT:-60}") rc
      repl::run sh "$q" "$in" 2>&1 | repl::capped > "$out.tmp"
      rc="${PIPESTATUS[0]}"
      ((rc == 124)) && printf 'stopped after %s seconds (FZX_REPL_RUN_TIMEOUT)\n' "${FZX_REPL_RUN_TIMEOUT:-60}" >> "$out.tmp"
      printf '%s' "$q" > "${out%.out}.query"
      mv -f -- "$out.tmp" "$out"
      printf 'refresh-preview\n'
      ;;
    path)
      # path <path>: the path as the query (change-query's colon form: a path may hold parentheses)
      [[ -n "${1-}" ]] && printf 'change-query:%s\n' "$1"
      ;;
  esac
  return 0
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" repl
  repl::action "$@"
}
