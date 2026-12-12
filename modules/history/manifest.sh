#!/usr/bin/env bash
# history menu entries

history::manifest() {
  fzx::entry history:directory "Command history in this directory (histdb)"
  fzx::entry history "Command history of every host (histdb)"
  fzx::entry history:host "Command history on this machine (histdb)"
}

history::applicable() {
  command -v sqlite3 > /dev/null && [[ -r "${FZX_HISTDB_FILE:-$HOME/.histdb/zsh-history.db}" ]]
}

history::summary() {
  local db="${FZX_HISTDB_FILE:-$HOME/.histdb/zsh-history.db}" where
  case "$1" in
    history:directory | history:host)
      # the list's own condition (the directory mode takes subdirectories and the resolved path too)
      declare -F history::where > /dev/null || source "$(dirname "${BASH_SOURCE[0]}")/source.sh"
      where="$(history::where "${1#history:}")"
      printf '%s\n' "$(fzx::plural "$(command sqlite3 -readonly "$db" "select count(distinct command_id) from history
        join places on places.id = history.place_id where $where" 2> /dev/null)" command)"
      ;;
    *) printf '%s, %s\n' "$(fzx::plural "$(command sqlite3 -readonly "$db" "select count(*) from commands" 2> /dev/null)" command)" \
      "$(fzx::plural "$(command sqlite3 -readonly "$db" "select count(distinct host) from places" 2> /dev/null)" host)" ;;
  esac
}

# every host's and this machine's history are the same in every directory, cached once for all; the
# directory's own is not
history::summary_global() { [[ "$1" != history:directory ]]; }
