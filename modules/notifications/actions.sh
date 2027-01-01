#!/usr/bin/env bash
# notifications actions on the selected ids (ID@TIME), all through `notifyd ctl`

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# notifications::_apps <ids...>: the programs that sent them, each once
notifications::_apps() {
  local id
  for id; do notifications::one "$id" | command jq -r .app; done | awk 'NF && !seen[$0]++'
}

# notifications::_show <ID@TIME>: a closed one again. notifyd finds it by its id, which updates share: an earlier version
# cannot be asked for
notifications::_show() {
  local last
  # shellcheck disable=SC2016
  last="$(notifications::json history | command jq -r --argjson id "${1%%@*}" "$NOTIFICATIONS_JQ"'map(select(.id == $id)) | max_by(.received) | key')" || return
  [[ "$last" == "$1" ]] || { printf 'a newer version replaced it: only that one can be shown again\n' >&2; return 1; }
  command notifyd ctl pop "${1%%@*}"
}

# notifications::action <name> [ids...]
notifications::action() {
  local action="${1:-}" mode="${FZX_MODE:-history}" id rc=0 out ids=() urls=() apps=() texts=()
  shift
  # rows without an id (a note) are none
  for id; do
    [[ -n "$id" ]] || continue
    [[ "$id" =~ ^[0-9]+@[0-9.]+$ ]] || { printf 'notifications: not a notification: %s\n' "$id" >&2; return 2; }
    ids+=("$id")
  done
  case "$action" in
    pause | undo | clear) ;;
    *) ((${#ids[@]})) || return 0 ;;
  esac
  case "$action" in
    show)
      for id in "${ids[@]}"; do
        if [[ "$mode" == open ]]; then command notifyd ctl action "${id%%@*}"; else notifications::_show "$id"; fi || rc=$?
      done > /dev/null
      return "$rc"
      ;;
    copy)
      fzx::require builtin
      # the ones still there; with none, the clipboard keeps what it has
      for id in "${ids[@]}"; do
        out="$(notifications::text "$id")"
        if [[ -n "$out" ]]; then texts+=("$out"); else printf 'notifications: nothing to copy: it is gone or has no text\n' >&2; rc=1; fi
      done
      ((${#texts[@]} == 0)) || printf '%s\n' "${texts[@]}" | fzx::clip || rc=$?
      return "$rc"
      ;;
    open)
      # shellcheck disable=SC2016
      mapfile -t urls < <(for id in "${ids[@]}"; do notifications::one "$id"; done | command jq -r "$NOTIFICATIONS_JQ"'
        (.summary, .body) // "" | gsub("&amp;"; "&") | match(link; "g").string | sub("[.,;:!?]+$"; "")' | awk '!seen[$0]++')
      ((${#urls[@]})) || { printf 'notifications: no web address in it\n' >&2; return 1; }
      fzx::require builtin
      fzx::open_url "${urls[@]}"
      ;;
    hide)
      fzx::require ask
      mapfile -t apps < <(notifications::_apps "${ids[@]}")
      printf -v out '%s, ' "${apps[@]}"
      fzx::ask "$FZX_STATE_DIR/notifications/.durations" "hide ${out%, } for (30m, 2h, 1d):" out || return 0
      for id in "${apps[@]}"; do command notifyd ctl hide --app="$id" --for="$out" || rc=$?; done
      ((rc == 0)) || fzx::pause "$rc"
      return "$rc"
      ;;
    unhide)
      mapfile -t apps < <(notifications::_apps "${ids[@]}")
      for id in "${apps[@]}"; do command notifyd ctl unhide --app="$id" || rc=$?; done > /dev/null
      return "$rc"
      ;;
    pause) command notifyd ctl toggle > /dev/null ;;
    remove)
      # updates of one share the id: forgotten once
      while IFS= read -r id; do
        if [[ "$mode" == open ]]; then command notifyd ctl close "$id"; else command notifyd ctl forget "$id"; fi || rc=$?
      done < <(printf '%s\n' "${ids[@]%%@*}" | awk '!seen[$0]++') > /dev/null
      return "$rc"
      ;;
    undo) command notifyd ctl forget --undo > /dev/null ;;
    clear)
      [[ "$mode" == history ]] || { printf 'notifications: only the history can be cleared\n' >&2; return 1; }
      command notifyd ctl forget --all > /dev/null
      ;;
    *)
      printf 'notifications: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" notifications
  notifications::action "$@"
}
