#!/usr/bin/env bash
# clipboard menu entries, where clipd (~/.shell) keeps the history; the pastes where fzx pasted something

clipboard::manifest() {
  fzx::entry clipboard "Clipboard history"
  fzx::entry clipboard:pastes "Paste history (clipboard, capture, tmux)"
  fzx::entry clipboard:now "What the clipboards hold now"
}

# clipboard::_pastes <var>: how many pastes are kept (lib/snippets.sh)
clipboard::_pastes() {
  local _p_dir _p_files
  fzx::require snippets
  fzx::snippets_dir _p_dir
  mapfile -t _p_files < <(command ls -1 -- "$_p_dir/history" 2> /dev/null)
  printf -v "$1" '%s' "${#_p_files[@]}"
}

clipboard::applicable() {
  local n
  command -v jq > /dev/null || return
  # fzx keeps the pastes itself, clipd or not
  if [[ "${1:-}" == clipboard:pastes ]]; then clipboard::_pastes n && ((n > 0)); else command -v clipd > /dev/null; fi
}

# clipboard::summary <target>: how many copies or pastes are kept, or whether anything records them
clipboard::summary() {
  local n pid
  if [[ "$1" == clipboard:pastes ]]; then clipboard::_pastes n && fzx::plural "$n" paste; return; fi
  IFS=$'\t' read -r n pid < <(clipd status --json 2> /dev/null | jq -r '[.history.entries, (.daemon_pid // 0)] | @tsv')
  case "$1" in
    clipboard:now) if [[ "${pid:-0}" != 0 ]]; then echo "clipd is recording"; else echo "clipd is not running"; fi ;;
    *) [[ -n "$n" ]] && fzx::plural "$n" copy copies ;;
  esac
}

# the clipboard is the machine's, not the directory's
clipboard::summary_global() { :; }
