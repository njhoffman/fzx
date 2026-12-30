#!/usr/bin/env bash
# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

tmux::preview() {
  tmux::args "$@" || return
  local id="${TMUX_IDS[0]:-}" display="${TMUX_IDS[1]:-}" metadata="${TMUX_IDS[2]:-}" pane
  # a display split for --freeze-left: the rest is the field after the name ctrl-y copies
  [[ -n "${TMUX_IDS[3]:-}" ]] && display+=" ${TMUX_IDS[3]}"
  [[ -n "$id" ]] || return 0
  case "${FZX_MODE:-sessions}" in
    sessions | windows | panes)
      printf '%s\n\n' "$display"
      pane="$(command tmux display-message -p -t "$id" '#{pane_id}')" || return
      tmux::capture "$pane"
      ;;
    buffers) command tmux show-buffer -b "$id" ;;
    keys | commands | options | variables | styles | formats | status | hooks)
      tmux::reference preview "$FZX_MODE" --identifier "$id" --metadata "${metadata:-\{\}}"
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  # shellcheck source=../../lib/core.sh
  declare -F fzx::require > /dev/null || source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" tmux
  tmux::preview "$@"
}
