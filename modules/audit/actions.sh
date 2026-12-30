#!/usr/bin/env bash
# audit actions, on the ids of source.sh. What changes the machine is audit's own command, in the
# foreground: it prints its plan and asks. A failure waits for a key, since execute would wipe the output.

[[ -n "${_FZX_CORE_LOADED:-}" ]] || source "${FZX_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}/lib/core.sh"

# audit::_file <id> <var>: the file or directory the item is about; fails for one that names none
audit::_file() {
  local _p="${1#*:}"
  case "${1%%:*}" in
    repos | scripts | configs) ;;
    # COMMAND:CHECK:SUBJECT, the subject a path (or PATH:LINE)
    findings) _p="${_p#*:}" _p="${_p#*:}" ;;
    *) return 1 ;;
  esac
  [[ -e "$_p" ]] || _p="${_p%:*}"
  [[ "$_p" == /* && -e "$_p" ]] || return 1
  printf -v "$2" '%s' "$_p"
}

# audit::_status <status> <id...>: the tasks' new status
audit::_status() {
  local status="$1" id rc=0
  shift
  for id; do
    [[ "$id" == tasks:* ]] || continue
    command audit todo set --quiet -- "${id#tasks:}" "$status" > /dev/null || rc=$?
  done
  return "$rc"
}

# audit::_rescan: the scan behind the mode's list; every stale one behind tasks and findings
audit::_rescan() {
  case "${FZX_MODE:-tasks}" in
    repos | scripts | configs) command audit "$FZX_MODE" --rescan --summary ;;
    bins) command audit packages --rescan --summary ;;
    runtimes) command audit packages runtimes --force > /dev/null ;;
    tasks | findings) command audit --rescan ;;
    *) return 0 ;;
  esac
}

# audit::action <action> <id...>
audit::action() {
  local action="${1:-}" id kind file rc=0
  local -a refs=() files=()
  shift
  case "$action" in
    "done") audit::_status "done" "$@"; return ;;
    wip) audit::_status in-progress "$@"; return ;;
    wont-do) audit::_status wont-do "$@"; return ;;
    reopen) audit::_status open "$@"; return ;;
    rescan)
      audit::_rescan || rc=$?
      fzx::pause "$rc"
      return
      ;;
    edit)
      for id; do audit::_file "$id" file && files+=("$file"); done
      if ((${#files[@]} == 0)); then
        printf 'audit: no file to edit there\n'
        fzx::pause 1
        return
      fi
      ${VISUAL:-${EDITOR:-vi}} "${files[@]}"
      return
      ;;
    update | clean) ;;
    *)
      printf 'audit: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac
  # the marked rows are one mode's
  kind="${1%%:*}"
  for id; do [[ "$id" == "$kind":?* ]] && refs+=("${id#*:}"); done
  ((${#refs[@]})) || return 0
  case "$action:$kind" in
    update:repos) command audit repos sync -- "${refs[@]}" ;;
    update:bins) command audit packages update -- "${refs[@]/#/bins:}" ;;
    # a runtime and each of its lines are rows of the same name
    update:runtimes)
      mapfile -t refs < <(printf '%s\n' "${refs[@]}" | awk '!seen[$0]++')
      command audit packages runtimes update -- "${refs[@]}"
      ;;
    clean:configs) command audit configs clean -- "${refs[@]}" ;;
    *)
      printf 'audit: %s does not apply to %s\n' "$action" "$kind"
      false
      ;;
  esac || rc=$?
  fzx::pause "$rc"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  # shellcheck source=../../lib/core.sh
  declare -F fzx::require > /dev/null || source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" audit
  audit::action "$@"
}
