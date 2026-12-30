#!/usr/bin/env bash
# audit source. Lines are "id<TAB>ref<TAB>display"; ref is what audit's commands take, and the id is
# MODE:ref, so preview and actions dispatch on it rather than on the mode:
#   tasks:ID  findings:COMMAND:CHECK:SUBJECT  repos:PATH  scripts:PATH  bins:NAME  runtimes:NAME
#   configs:PATH  runs:ID  fixes:TASK-KEY or fixes:MANAGER:NAME
# Mode from $FZX_MODE. Every list is audit's own (`audit ... --fzf`: ref, tab, colored row) from its saved
# scans; only runtimes looks at the machine (and saves a packages scan, as audit packages runtimes does).
# $FZX_TOGGLES: closed (tasks: done, won't do and resolved ones too).

# audit::has: an audit whose lists take --fzf (0.79.0)
audit::has() { command -v audit > /dev/null; }

# audit::args <mode> <var>: the audit command of a mode's list, as an array
audit::args() {
  local -n _args="$2"
  case "$1" in
    tasks)
      _args=(todo)
      [[ " ${FZX_TOGGLES:-} " == *" closed "* ]] && _args+=(--all)
      ;;
    repos | scripts) _args=("$1") ;;
    bins | runtimes) _args=(packages "$1") ;;
    configs) _args=(configs --orphans) ;;
    runs) _args=(history runs --limit "${FZX_AUDIT_RUNS:-200}") ;;
    fixes) _args=(history runs fixes --limit "${FZX_AUDIT_FIXES:-500}") ;;
    *) return 1 ;;
  esac
  _args+=(--fzf --quiet)
}

# audit::_rows <mode>: audit's lines as rows of the mode
audit::_rows() {
  LC_ALL=C awk -v m="$1" '{ i = index($0, "\t"); if (i > 1) print m ":" substr($0, 1, i) substr($0, 1, i) substr($0, i + 1) }'
}

# audit::_findings: every command's findings, each command's list on its own (one never scanned has none),
# all read at once and printed in the commands' order with the command first
audit::_findings() {
  local dir c pids=() color=$'\e['"${FZX_COLORS[audit_command]:-38;5;110}m"
  fzx::mktemp dir -d || return
  # shellcheck disable=SC2064  # the path is fixed now
  trap "rm -rf -- '$dir'" RETURN
  for c in "${FZX_AUDIT_COMMANDS[@]}"; do
    command audit "$c" --min-severity "${FZX_AUDIT_SEVERITY:-info}" --fzf --quiet > "$dir/$c" 2> "$dir/$c.err" &
    pids+=("$!")
  done
  # one with no saved scan exits non-zero
  ((${#pids[@]} == 0)) || wait "${pids[@]}" || :
  for c in "${FZX_AUDIT_COMMANDS[@]}"; do
    LC_ALL=C awk -v c="$c" -v color="$color" '{ i = index($0, "\t"); if (i > 1) { r = substr($0, 1, i); printf "findings:%s%s%s%-12s\033[0m %s\n", r, r, color, c, substr($0, i + 1) } }' "$dir/$c"
    # a real failure is logged; a command with no saved scan is not one
    [[ -s "$dir/$c.err" ]] && ! grep -q 'no saved' "$dir/$c.err" && cat -- "$dir/$c.err" >&2
  done
  return 0
}

# audit::_empty <mode>: what an empty list says
audit::_empty() {
  case "$1" in
    tasks) printf 'no open tasks' ;;
    findings) printf 'no findings, or nothing scanned yet (audit -r scans)' ;;
    configs) printf 'no orphaned configs' ;;
    *) printf 'no %s' "$1" ;;
  esac
}

audit::source() {
  local mode="${FZX_MODE:-tasks}" out err rc msg
  local -a args
  audit::has || {
    printf 'audit: audit is not installed\n' >&2
    return 1
  }
  if [[ "$mode" == findings ]]; then
    # a failure is one, not an empty list
    local -
    set -o pipefail
    audit::_findings | fzx::or_note 2 "$(audit::_empty findings)"
    return
  fi
  audit::args "$mode" args || {
    printf 'audit: unknown mode: %s\n' "$mode" >&2
    return 2
  }
  fzx::mktemp err || return
  # shellcheck disable=SC2064  # the path is fixed now
  trap "rm -f -- '$err'" RETURN
  out="$(command audit "${args[@]}" 2> "$err")"
  rc=$?
  if ((rc)); then
    msg="$(tr '\n' ' ' < "$err")"
    msg="${msg% }"
    printf '%s\n' "${msg:-audit: exit $rc}" >&2
    fzx::note_row 2 "${msg:-audit: exit $rc}"
    return 1
  fi
  if [[ -n "$out" ]]; then audit::_rows "$mode" <<< "$out"; fi | fzx::or_note 2 "$(audit::_empty "$mode")"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  FZX_STANDALONE=1
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" audit
  audit::source "$@"
}
