#!/usr/bin/env bash
# fzx menu entries: the history, once there is an entry

fzx::manifest() {
  fzx::entry fzx:history "fzx history: screens left, to open again"
  fzx::entry fzx:times "fzx times: how fast each module is"
  fzx::entry fzx:stats "fzx stats: how each module is used"
}

# fzx::applicable <target>: history with an entry, times with stats recorded
fzx::applicable() {
  local d
  if [[ "${1:-}" == fzx:times || "${1:-}" == fzx:stats ]]; then
    [[ -s "${FZX_STATS_FILE:-$FZX_STATE_DIR/stats.tsv}" ]]
    return
  fi
  for d in "${FZX_SNAPSHOT_DIR:-$FZX_STATE_DIR/snapshots}"/*/; do
    [[ -f "$d/at" ]] && return 0
  done
  return 1
}

# fzx::summary <target>: how many entries, and the newest one's age; times: modules timed, the slowest source
fzx::summary() {
  local entries at="" now ago
  if [[ "${1:-}" == fzx:times ]]; then
    fzx::require stats
    fzx::stats_modules | awk -F'\t' 'NR > 1 && $6 > 0 { n++; if ($8 + 0 > max) { max = $8 + 0; m = $1 } }
      END { if (!n) print "nothing timed yet"; else printf "%d modules timed, the slowest source %s (p95 %.1fs)\n", n, m, max / 1000 }'
    return 0
  fi
  if [[ "${1:-}" == fzx:stats ]]; then
    fzx::require stats
    fzx::stats_modules | awk -F'\t' 'NR > 1 && $2 > 0 { n++; t += $2; if ($2 > max) { max = $2; m = $1 } }
      END { if (!n) print "no runs yet"; else printf "%d runs of %d modules, the most %s\n", t, n, m }'
    return 0
  fi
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
