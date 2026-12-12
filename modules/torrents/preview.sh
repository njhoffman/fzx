#!/usr/bin/env bash
# torrents preview: what a torrent is doing, its trackers, and its files with how much of each is here
# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# torrents::preview <hash>
torrents::preview() {
  local data b=$'\e[1m' d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m' e=$'\e['"${FZX_COLORS[torrents_error]:-38;5;203}m"
  [[ -n "${1:-}" ]] || return 0
  [[ -n "${NO_COLOR:+x}" ]] && b="" d="" r="" e=""
  data="$(torrents::get '["name","status","error","errorString","percentDone","metadataPercentComplete","recheckProgress",
    "leftUntilDone","sizeWhenDone","haveValid","rateDownload","rateUpload","eta","uploadRatio","uploadedEver","downloadDir","addedDate",
    "doneDate","peersConnected","peersSendingToUs","peersGettingFromUs","trackerStats","files","fileStats","comment"]' "$1" 2>&1)" || {
    printf '%s\n' "$data"
    return 1
  }
  command jq -r --arg b "$b" --arg d "$d" --arg r "$r" --arg e "$e" "$TORRENTS_JQ"'
    def row($k; $v): if $v == "" or $v == null then empty else "\($d)\($k + "            " | .[:12])\($r)\($v)" end;
    def day: if . > 0 then strflocaltime("%Y-%m-%d %H:%M") else "" end;
    if .torrents == [] then "not there any more" else .torrents[0] |
      "\($b)\(.name | plain)\($r)",
      row("state"; "\(state), \(percent)" + (if .status == 4 and .eta >= 0 then ", \(.eta | span) left" else "" end)),
      (if .error != 0 then row("error"; "\($e)\(.errorString | plain)\($r)") else empty end),
      row("size"; "\(.sizeWhenDone | size)" + (if .leftUntilDone > 0 then ", \(.leftUntilDone | size) to go" else "" end)),
      row("speed"; "↓ \(.rateDownload | size)/s  ↑ \(.rateUpload | size)/s"),
      row("uploaded"; "\(.uploadedEver | size)" + (if .uploadRatio >= 0 then ", ratio \(.uploadRatio * 100 | floor / 100)" else "" end)),
      row("peers"; "\(.peersConnected) connected, \(.peersSendingToUs) sending, \(.peersGettingFromUs) getting"),
      row("directory"; .downloadDir | plain),
      row("added"; .addedDate | day),
      row("completed"; .doneDate | day),
      row("comment"; .comment | plain),
      (if .trackerStats != [] then "", "\($b)trackers\($r)" else empty end),
      (.trackerStats[] | "  \(.host | plain)  \($d)\(.seederCount | if . < 0 then "?" else . end) seeds, \(.leecherCount | if . < 0 then "?" else . end) peers  \(.lastAnnounceResult | plain)\($r)"),
      "", "\($b)files\($r)",
      (if .files == [] then "  not known yet" else empty end),
      (. as $t | range([(.files | length), 500] | min) | . as $i | $t.files[$i] as $f |
        "  \($d)\((if $t.fileStats[$i].wanted == false then "skip" elif $f.length == 0 then "100%" else "\($f.bytesCompleted / $f.length * 100 | floor)%" end) | "    " + . | .[-4:])\($r)  \("         " + ($f.length | size) | .[-9:])  \($f.name | plain)"),
      (if (.files | length) > 500 then "  \($d)and \((.files | length) - 500) more\($r)" else empty end)
    end' <<< "$data" | fzx::glyphs_plain
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "${FZX_ROOT:-$(dirname "${BASH_SOURCE[0]}")/../..}/lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" torrents
  torrents::preview "$@"
}
