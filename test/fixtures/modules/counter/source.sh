#!/usr/bin/env bash
# counter source: increments $COUNTER_FILE on each run so tests can tell cache hits from source runs.
# Lines are prefixed with $FZX_MODE. COUNTER_FAIL=1 prints a partial line and exits 3 (COUNTER_FAIL_MSG: on stderr; COUNTER_QUIET: no stderr line per run). COUNTER_WATCHER=FILE
# leaves a process running, as a module's file watcher does (stdio closed; its pid in FILE). COUNTER_COLOR colors
# the rows (and the preview) whatever NO_COLOR says.

counter::source() {
  local n=0
  [[ -f "$COUNTER_FILE" ]] && n="$(< "$COUNTER_FILE")"
  n=$((n + 1))
  printf '%s' "$n" > "$COUNTER_FILE"
  [[ -n "${COUNTER_QUIET:-}" ]] || printf 'counter stderr run %s\n' "$n" >&2
  if [[ -n "${COUNTER_WATCHER:-}" ]]; then
    sleep 30 > /dev/null 2>&1 &
    printf '%s' "$!" > "$COUNTER_WATCHER"
  fi
  if [[ -n "${COUNTER_FAIL:-}" ]]; then
    [[ -n "${COUNTER_FAIL_MSG:-}" ]] && printf '%s\n' "$COUNTER_FAIL_MSG" >&2
    printf 'partial-%s\n' "$n"
    return 3
  fi
  if [[ -n "${COUNTER_COLOR:-}" ]]; then
    # colored without asking about NO_COLOR, as git --color=always is
    printf '\e[32m%s:item-%s-a\e[0m\n\e[1m%s:item-%s-b\e[0m\n' "${FZX_MODE:-}" "$n" "${FZX_MODE:-}" "$n"
  else
    printf '%s:item-%s-a\n%s:item-%s-b\n' "${FZX_MODE:-}" "$n" "${FZX_MODE:-}" "$n"
  fi
  (($#)) && printf 'args:%s\n' "$*"
  return 0
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && counter::source "$@"
