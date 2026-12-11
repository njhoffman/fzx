#!/usr/bin/env bash
# torrents menu entries, where Transmission answers

torrents::manifest() {
  fzx::entry torrents "Torrents (Transmission)"
}

torrents::applicable() {
  command -v curl > /dev/null && command -v jq > /dev/null || return 1
  # any answer will do: the first is always 409 (no session id yet)
  curl -s -o /dev/null --max-time 1 "${FZX_TORRENTS_URL:-http://127.0.0.1:9091/transmission/rpc}"
}

torrents::summary() {
  # shellcheck source=./source.sh
  source "$(dirname "${BASH_SOURCE[0]}")/source.sh"
  torrents::rpc session-stats 2> /dev/null | command jq -r "$TORRENTS_JQ"'
    "\(.torrentCount) torrent\(if .torrentCount == 1 then "" else "s" end), \(.activeTorrentCount) active" +
    (if .downloadSpeed > 0 then ", ↓ \(.downloadSpeed | size)/s" else "" end)'
}

# the summary is cached once for every directory: it describes the machine, not the directory
torrents::summary_global() { :; }
