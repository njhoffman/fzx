#!/usr/bin/env bash
# fzx menu entries: the history, once there is an entry

fzx::manifest() {
  fzx::entry fzx:history "fzx history: screens left, to open again"
}

# fzx::applicable <target>: history with an entry
fzx::applicable() {
  local d
  for d in "${FZX_SNAPSHOT_DIR:-$FZX_STATE_DIR/snapshots}"/*/; do
    [[ -f "$d/at" ]] && return 0
  done
  return 1
}

# fzx::summary <target>: how many entries, and the newest one's age
fzx::summary() {
  local entries at="" now ago
  fzx::require snapshot
  fzx::snap_entries entries
  ((${#entries[@]})) || { printf 'none yet\n'; return 0; }
  fzx::_kv_get "$FZX_SNAPSHOT_DIR/${entries[0]}/at" at || at=0
  fzx::now_ms now
  source "$(dirname "${BASH_SOURCE[0]}")/source.sh"
  fzx::_fm_ago "$at" "$now" ago
  printf '%s entries, the newest %s ago\n' "${#entries[@]}" "$ago"
}

# the same in every directory
fzx::summary_global() { :; }
