#!/usr/bin/env bash
# tests actions on the selected ids (a run's directory; a failing test's: the directory, \x1f, its number)
#   show:      an active run's tmux pane (switch-client), a finished one replayed: test-progress watch -r bar --hold
#   rerun:     test-progress -C ROOT (the project's runner, detected) in a new tmux window, per project
#   log:       the run's output.log in $PAGER
#   stop:      SIGINT to an active run's test-progress (its pid in the start record); it ends as aborted
#   dashboard: test-progress dashboard (every active run, live)
#   follow:    test-progress watch --follow PROJECT in a tmux split beside this pane
# tests::go_targets serves the go built-in (ctrl-e): a failing test's file and line, a run's project root.

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# tests::active <run dir>: the run has no end record and its test-progress is alive
tests::active() {
  local pid
  [[ "$(command tail -n1 -- "$1/events.jsonl" 2> /dev/null)" != *'"t": "end"'* ]] || return 1
  pid="$(tests::start "$1" .pid)"
  [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2> /dev/null || return 1
  # a run that was killed left no end record, and its pid may be another process's by now
  [[ ! -r "/proc/$pid/cmdline" ]] || grep -qa test-progress "/proc/$pid/cmdline"
}

# tests::_test_line <run dir> <n> <var>: where test n is, "PATH<TAB>LINE" (PATH absolute): bats' "(in test file
# FILE, line N)" message, else the result's file and the line naming the test there (grep), else the file alone
tests::_test_line() {
  local -n _tl_out="$3"
  local _tl_cwd _tl_file="" _tl_line="" _tl_name="" _tl_loc
  _tl_out=""
  _tl_cwd="$(tests::start "$1" .cwd)"
  [[ -n "$_tl_cwd" ]] || _tl_cwd="$(tests::start "$1" .root)"
  _tl_loc="$(command jq -r --argjson n "$2" 'select(.t == "message" and .n == $n) | .text
    | capture("\\(in test file (?<f>[^,]+), line (?<l>[0-9]+)\\)")? | "\(.f)\t\(.l)"' -- "$1/events.jsonl" 2> /dev/null |
    command head -n1)"
  if [[ -n "$_tl_loc" ]]; then
    _tl_file="${_tl_loc%%$'\t'*}" _tl_line="${_tl_loc#*$'\t'}"
  else
    IFS=$'\t' read -r _tl_file _tl_name < <(command jq -r --argjson n "$2" \
      'select(.t == "result" and .n == $n) | [(.file // ""), .name] | @tsv' -- "$1/events.jsonl" 2> /dev/null)
  fi
  [[ -n "$_tl_file" ]] || return 1
  [[ "$_tl_file" == /* ]] || _tl_file="$_tl_cwd/$_tl_file"
  [[ -f "$_tl_file" ]] || return 1
  if [[ -z "$_tl_line" && -n "$_tl_name" ]]; then
    _tl_line="$(command grep -nF -- "$_tl_name" "$_tl_file" 2> /dev/null | command head -n1 | cut -d: -f1)"
  fi
  _tl_out="$_tl_file"$'\t'"${_tl_line:-1}"
}

# tests::go_targets <ids...>: for the go built-in, "PATH<TAB>LINE" per failing test, the project root per run
tests::go_targets() {
  local id dir root t
  for id; do
    dir="${id%%$'\x1f'*}"
    if [[ "$id" == *$'\x1f'* ]] && tests::_test_line "$dir" "${id#*$'\x1f'}" t; then
      printf '%s\n' "$t"
    else
      root="$(tests::start "$dir" .root)"
      [[ -n "$root" ]] && printf '%s\n' "$root"
    fi
  done
}

# tests::_project <run dir>: the run's project (its directory's parent's name)
tests::_project() {
  local p="${1%/}"
  p="${p%/*}"
  printf '%s' "${p##*/}"
}

tests::action() {
  local action="${1:-}" cmd id dir pane root pid project rc=0 seen=" " kind
  shift
  [[ "${1:-}" == -- ]] && shift
  cmd="$(tests::cmd)" || { printf 'tests: test-progress is not installed (FZX_TESTS_CMD)\n' >&2; return 2; }
  case "$action" in
    show)
      [[ -n "${1:-}" ]] || return 0
      dir="${1%%$'\x1f'*}"
      pane="$(tests::start "$dir" .tmux.pane)"
      if [[ -n "${TMUX:-}" && -n "$pane" ]] && tests::active "$dir" &&
        [[ "$(command tmux display-message -p -t "$pane" '#{pane_id}' 2> /dev/null)" == "$pane" ]]; then
        command tmux switch-client -t "$pane" \; select-window -t "$pane" \; select-pane -t "$pane"
      else
        "$cmd" watch -r bar --hold -- "$dir"
        return 0
      fi
      ;;
    rerun | follow)
      [[ -n "${TMUX:-}" ]] || { printf 'tests: %s needs tmux\n' "$action" >&2; return 1; }
      for id; do
        dir="${id%%$'\x1f'*}"
        project="$(tests::_project "$dir")"
        # a lint run is rerun as a lint
        kind="$(tests::start "$dir" .kind)"
        [[ "$kind" == lint ]] || kind=tests
        # once per project and kind
        [[ "$seen" == *" $project:$kind "* ]] && continue
        seen+="$project:$kind "
        root="$(tests::start "$dir" .root)"
        [[ -d "$root" ]] || { printf 'tests: %s: no project directory (%s)\n' "$project" "${root:-none recorded}" >&2; rc=1; continue; }
        local at name
        fzx::tmux_literal "$root" at
        fzx::tmux_literal "$kind:$project" name
        if [[ "$action" == rerun && "$kind" == lint ]]; then
          command tmux new-window -a ${FZX_ORIGIN_PANE:+-t "$FZX_ORIGIN_PANE"} -c "$at" -n "$name" \
            -- "$cmd" lint -C "$root" || rc=1
        elif [[ "$action" == rerun ]]; then
          command tmux new-window -a ${FZX_ORIGIN_PANE:+-t "$FZX_ORIGIN_PANE"} -c "$at" -n "$name" \
            -- "$cmd" -C "$root" || rc=1
        else
          fzx::require sidepane
          fzx::side_pane "${FZX_ORIGIN_PANE:-}" 45% -c "$at" -- "$cmd" watch --follow "$project" || rc=1
        fi
      done
      ;;
    log)
      [[ -n "${1:-}" ]] || return 0
      dir="${1%%$'\x1f'*}"
      [[ -f "$dir/output.log" ]] || { printf 'tests: no output log in %s\n' "$dir" >&2; return 1; }
      ${PAGER:-less -R} "$dir/output.log"
      ;;
    stop)
      for id; do
        dir="${id%%$'\x1f'*}"
        if ! tests::active "$dir"; then
          printf 'tests: %s is not running\n' "$(tests::_project "$dir")/${dir##*/}" >&2
          rc=1
          continue
        fi
        pid="$(tests::start "$dir" .pid)"
        kill -INT "$pid" || rc=1
      done
      ;;
    dashboard) "$cmd" dashboard ;;
    *)
      printf 'tests: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac
  return "$rc"
}

# tests::transform <watch>
#   watch  the list's reload timer while a run is going (tests::watch_start runs it in a process group of its own)
tests::transform() {
  case "${1:-}" in
    watch) tests::watch "$FZX_SESSION_DIR/fzf.sock" ;;
    *)
      printf 'tests: unknown transform: %s\n' "${1:-}" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" tests
  tests::action "$@"
}
