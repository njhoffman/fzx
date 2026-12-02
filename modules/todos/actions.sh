#!/usr/bin/env bash
# todos actions. edit and done take item ids ("file\x1fstart line\x1ftitle"); paste takes a tmux pane and
# the printable lines.
# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# todos::done <id>: check the item's box, only when the line still holds that open item (the file may have
# changed since the list was read). The file is rewritten through a temporary file in its directory with
# its mode kept, then renamed over it.
todos::done() {
  local file start title found tmp
  IFS=$'\x1f' read -r file start title <<< "$1"
  [[ -f "$file" && "$start" =~ ^[0-9]+$ ]] || { printf 'todos: not an item id: %s\n' "$1" >&2; return 2; }
  found="$(todos::parse "$file" | awk -F'\t' -v n="$start" '$1 == n { print $4 }')"
  if [[ "$found" != "$title" ]] || ! sed -n "${start}p" "$file" | grep -q '^- \[ \] '; then
    printf 'todos: %s:%s is no longer the open item "%s" (the file changed; reload)\n' "$file" "$start" "$title" >&2
    return 1
  fi
  tmp="$(mktemp "${file%/*}/.todos-done.XXXXXX")" || return
  if ! awk -v n="$start" 'NR == n { sub(/^- \[ \] /, "- [x] ") } { print }' "$file" > "$tmp" ||
    ! chmod --reference="$file" -- "$tmp" || ! mv -f -- "$tmp" "$file"; then
    rm -f -- "$tmp"
    return 1
  fi
}

# todos::go_targets <id...>: the go built-in's targets (lib/go.sh), "FILE<tab>LINE" for each item
todos::go_targets() {
  local id file start _title
  for id in "$@"; do
    IFS=$'\x1f' read -r file start _title <<< "$id"
    [[ -n "$file" ]] && printf '%s\t%s\n' "$file" "$start"
  done
}

# todos::action <edit|done|paste> <args...>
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
    paste)
      pane="${1:-}"
      shift
      [[ "$pane" =~ ^%[0-9]+$ ]] || { printf 'todos: --paste needs a tmux pane id (%%N): %s\n' "$pane" >&2; return 2; }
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
