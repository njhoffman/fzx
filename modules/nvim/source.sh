#!/usr/bin/env bash
# nvim source: "id<TAB>display<TAB>path<TAB>line<TAB>unsaved" per mode. buffers: id PID:BUFNR, the file at the buffer's
# cursor line; instances: id PID, its directory; oldfiles: id and path the file. An nvim that does not answer
# (suspended, or waiting at a prompt) is one row, id PID, in buffers too. $FZX_SORT (buffers): recent (default) or name.
# $FZX_TOGGLES: unsaved (only rows with unsaved changes), headless (also nvims no screen is attached to).

# nvim::_list: the running nvims, each with its tmux pane (lib/nvim.sh; the pane line: id, pid, where it is)
nvim::_list() {
  fzx::require nvim
  command tmux list-panes -a -F '#{pane_id} #{pane_pid} #{session_name}:#{window_index} #{window_name}' 2> /dev/null | fzx::nvim_panes
}

# nvim::_python <mode>: what rows.py makes of them
nvim::_python() {
  nvim::_list | FZX_NVIM_TIMEOUT="${FZX_NVIM_TIMEOUT:-2}" FZX_SORT="${FZX_SORT:-}" FZX_TOGGLES="${FZX_TOGGLES:-}" \
    C_NAME="${FZX_COLORS[nvim_name]:-1;38;5;111}" C_DIM="${FZX_COLORS[dim]:-38;5;244}" \
    C_UNSAVED="${FZX_COLORS[nvim_unsaved]:-38;5;215}" C_STUCK="${FZX_COLORS[nvim_stuck]:-38;5;203}" \
    python3 -I "$(dirname "${BASH_SOURCE[0]}")/rows.py" "$1"
}

nvim::source() {
  command -v nvim > /dev/null || { printf 'nvim: nvim is not installed\n' >&2; return 2; }
  command -v python3 > /dev/null || { printf 'nvim: python3 is not installed\n' >&2; return 2; }
  case "${FZX_MODE:-buffers}" in
    buffers)
      # the columns, for a view with a header row (FZX_SORT_HEADER, lib/header.sh)
      fzx::require header
      fzx::header_print 1 "$([[ "${FZX_SORT:-}" == name ]] && echo NAME)" "" 1 0 NAME 40 0 WHERE 24 0 DIRECTORY 0 0
      fzx::noted 1 "$([[ " ${FZX_TOGGLES:-} " == *" unsaved "* ]] && echo "no buffer has unsaved changes" || echo "no nvim is running")" \
        nvim::_python buffers
      ;;
    instances)
      fzx::noted 1 "$([[ " ${FZX_TOGGLES:-} " == *" unsaved "* ]] && echo "no nvim has unsaved changes" || echo "no nvim is running")" \
        nvim::_python instances
      ;;
    oldfiles) fzx::noted 1 "nvim has no recent files" nvim::_python oldfiles ;;
    *)
      printf 'nvim: unknown mode: %s\n' "$FZX_MODE" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "${FZX_ROOT:-$(dirname "${BASH_SOURCE[0]}")/../..}/lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" nvim
  nvim::source "$@"
}
