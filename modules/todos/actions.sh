#!/usr/bin/env bash
# todos actions. edit and done take item ids ("file\x1fstart line\x1ftitle"); paste takes a tmux pane and
# the printable lines.
# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"
# todos::_mark <id> <from regex> <to> <what>: the item's checkbox changed in its file, from a box the regex
# matches (an ERE on the line's start) to <to> ("- [x] ", "- [~] ", "- [ ] "), after checking the item is still
# the one the id names (its title at that line); the file replaced in one step
todos::_mark() {
  local file start title found tmp from="$2" to="$3"
  IFS=$'\x1f' read -r file start title <<< "$1"
  [[ -f "$file" && "$start" =~ ^[0-9]+$ ]] || { printf 'todos: not an item id: %s\n' "$1" >&2; return 2; }
  found="$(todos::parse "$file" | awk -F'\t' -v n="$start" '$1 == n { print $4 }')"
  if [[ "$found" != "$title" ]] || ! sed -n "${start}p" "$file" | grep -qE "^- \\[($from)\\] "; then
    printf 'todos: %s:%s is no longer the %s item "%s" (the file changed; reload)\n' "$file" "$start" "$4" "$title" >&2
    return 1
  fi
  tmp="$(mktemp "${file%/*}/.todos-mark.XXXXXX")" || return
  if ! awk -v n="$start" -v to="$to" 'NR == n { sub(/^- \[[ ~xX]\] /, to) } { print }' "$file" > "$tmp" ||
    ! chmod --reference="$file" -- "$tmp" || ! mv -f -- "$tmp" "$file"; then
    rm -f -- "$tmp"
    return 1
  fi
}

# todos::done <id>: the open item (or the one being worked on) ticked: "- [x] "
todos::done() { todos::_mark "$1" ' |~' '- [x] ' open; }

# todos::wip <id>: an open item marked as being worked on ("- [~] "), or one that is back to open
todos::wip() {
  local file start _t line
  IFS=$'\x1f' read -r file start _t <<< "$1"
  line="$(sed -n "${start}p" "$file" 2> /dev/null)"
  if [[ "$line" == "- [~] "* ]]; then todos::_mark "$1" '~' '- [ ] ' open; else todos::_mark "$1" ' ' '- [~] ' open; fi
}

# todos::claim <id>: an open item marked as being worked on; one already marked (or done) is left as it is
todos::claim() {
  local file start _t line
  IFS=$'\x1f' read -r file start _t <<< "$1"
  line="$(sed -n "${start}p" "$file" 2> /dev/null)"
  [[ "$line" == "- [ ] "* ]] || return 0
  todos::_mark "$1" ' ' '- [~] ' open
}

# todos::go_targets <id...>: the go built-in's targets (lib/go.sh), "FILE<tab>LINE" for each item
todos::go_targets() {
  local id file start _title
  for id in "$@"; do
    IFS=$'\x1f' read -r file start _title <<< "$id"
    [[ -n "$file" ]] && printf '%s\t%s\n' "$file" "$start"
  done
}

# todos::action <edit|done|wip|send|paste> <args...> (send: the ids, then their lines, as many of each)
todos::action() {
  local action="${1:-}" id file start _title pane editor
  shift
  case "$action" in
    edit)
      IFS=$'\x1f' read -r file start _title <<< "${1:-}"
      [[ -f "$file" ]] || return 0
      # $EDITOR can name a shell function (a script cannot run one): fall back to nvim, then vi
      read -ra editor <<< "${VISUAL:-${EDITOR:-vi}}"
      type -P "${editor[0]}" > /dev/null || editor=("$(type -P nvim || echo vi)")
      "${editor[@]}" "+$start" -- "$file"
      ;;
    done)
      for id in "$@"; do todos::done "$id" || return; done
      ;;
    wip)
      for id in "$@"; do todos::wip "$id" || return; done
      ;;
    send)
      # what --to / --paste sends (FZX_OUTPUT_ACTION): the items marked as being worked on, then their lines
      # printed for the pane. A failed mark does not hold the paste back: it is said and the lines still go
      local n=$(($# / 2)) i
      for ((i = 1; i <= n; i++)); do todos::claim "${!i}" || :; done
      printf '%s\n' "${@:n+1}"
      ;;
    paste)
      pane="${1:-}"
      shift
      [[ "$pane" =~ ^%[0-9]+$ ]] || { printf 'todos: --paste needs a tmux pane id (%%N): %s\n' "$pane" >&2; return 2; }
      # the ids, then their lines: the items are marked as being worked on, the lines pasted
      local n=$(($# / 2)) i
      for ((i = 1; i <= n; i++)); do todos::claim "${!i}" || :; done
      set -- "${@:n+1}"
      # bracketed paste: the lines arrive as typed text, nothing is submitted. The tmux server pastes 0.3s
      # later, not this process: in a popup (a pane of its own in tmux 3.9) the target's shell may still be
      # running the command that opened it, and /todo-pop's hook has not returned yet.
      fzx::require output
      fzx::output_send_pane "$pane" 0.3 "$@"
      ;;
    *)
      printf 'todos: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac
}

# todos::transform <watch>
#   watch  the list's file watcher (todos::watch_start runs it in a process group of its own)
todos::transform() {
  case "${1:-}" in
    watch) todos::watch "$FZX_SESSION_DIR/fzf.sock" "$FZX_SESSION_DIR/state/todos_watch" ;;
    *)
      printf 'todos: unknown transform: %s\n' "${1:-}" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" todos
  todos::action "$@"
}
