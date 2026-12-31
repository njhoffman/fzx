#!/usr/bin/env bash
# clipboard menu entries, where clipd (~/.shell) keeps the history

clipboard::manifest() {
  fzx::entry clipboard "Clipboard history"
  fzx::entry clipboard:now "What the clipboards hold now"
}

clipboard::applicable() {
  command -v clipd > /dev/null && command -v jq > /dev/null
}

# clipboard::summary <target>: how many copies are kept, or whether anything records them
clipboard::summary() {
  local n pid
  IFS=$'\t' read -r n pid < <(clipd status --json 2> /dev/null | jq -r '[.history.entries, (.daemon_pid // 0)] | @tsv')
  case "$1" in
    clipboard:now) if [[ "${pid:-0}" != 0 ]]; then echo "clipd is recording"; else echo "clipd is not running"; fi ;;
    *) [[ -n "$n" ]] && fzx::plural "$n" copy copies ;;
  esac
}

# the clipboard is the machine's, not the directory's
clipboard::summary_global() { :; }
