#!/usr/bin/env bash
# torrents source: "hash<TAB>display<TAB>name<TAB>path" per torrent, the path being where its data is (or will be).
# Modes: all, active (downloading or seeding), done (complete). $FZX_SORT: queue (default), added, name, size, ratio.
# From Transmission's web API (its "RPC", the form every version from 2.40 to 4.1 takes), through curl and jq.

# jq helpers: sizes as Transmission writes them (decimal), times, and text of other people's as one plain line
# shellcheck disable=SC2034  # the preview and the summary use it too
TORRENTS_JQ='
  def plain: tostring | gsub("[\u0000-\u001f\u007f-\u009f]"; " ");
  def size: if . < 1000 then "\(floor) B"
    elif . < 1e6 then "\(. / 100 | floor / 10) kB"
    elif . < 1e9 then "\(. / 1e5 | floor / 10) MB"
    elif . < 1e12 then "\(. / 1e8 | floor / 10) GB"
    else "\(. / 1e11 | floor / 10) TB" end;
  def span: if . < 0 then "" elif . < 60 then "\(floor)s" elif . < 3600 then "\(. / 60 | floor)m"
    elif . < 86400 then "\(. / 3600 | floor)h" else "\(. / 86400 | floor)d" end;
  def complete: .metadataPercentComplete == 1 and .leftUntilDone == 0;
  def state: if .error == 3 then "error" elif .status == 0 then (if complete then "done" else "paused" end)
    elif .status == 2 then "checking" elif .status == 4 then "downloading" elif .status == 6 then "seeding" else "queued" end;
  def percent: if .metadataPercentComplete < 1 then "magnet" elif .status == 2 then "\(.recheckProgress * 100 | floor)%"
    else "\(.percentDone * 100 | floor)%" end;
'

# torrents::rpc <method> [arguments, JSON on stdin with "-"]: the answer's arguments as JSON; what went wrong on stderr.
# Transmission refuses a request without its session id, answering 409 with the id to send back: the id is kept
# in $FZX_CACHE_DIR/torrents/session (with the URL it is for), so a call is one request until the id changes
torrents::rpc() {
  local body args='{}' out code id="" auth="${FZX_TORRENTS_AUTH:-}" url="${FZX_TORRENTS_URL:-http://127.0.0.1:9091/transmission/rpc}" try
  local kept="$FZX_CACHE_DIR/torrents/session" kurl="" kid="" sent
  [[ "${2:-}" != - ]] || args="$(cat)"
  body="$(command jq -c --arg m "$1" '{method: $m, arguments: .}' <<< "$args")" || return 1
  # the password through a config on a descriptor, since a command line is everyone's to read
  auth="${auth//\\/\\\\}"
  auth="${auth//\"/\\\"}"
  [[ -r "$kept" ]] && IFS=$'\t' read -r kurl kid < "$kept" && [[ "$kurl" == "$url" ]] && id="$kid"
  for try in 1 2; do
    sent="$id"
    out="$(command curl -s --max-time "${FZX_TORRENTS_TIMEOUT:-5}" -K /dev/fd/9 -H 'Content-Type: application/json' \
      -H "X-Transmission-Session-Id: $id" -w '\n%{http_code} %header{x-transmission-session-id}' --data-binary @- -- "$url" <<< "$body" 9<<< "${auth:+user = \"$auth\"}")" || {
      printf 'torrents: Transmission does not answer at %s\n' "$url" >&2
      printf 'In the Transmission app: Edit > Preferences > Remote > Allow remote access (or run transmission-daemon)\n' >&2
      return 1
    }
    read -r code id <<< "${out##*$'\n'}"
    [[ "$code" == 409 && -n "$id" ]] || break
  done
  # the id the answered request carried, when it is not the kept one: kept for the next call
  [[ "$code" == 200 && -n "$sent" && "$sent" != "$kid" ]] && mkdir -p -- "${kept%/*}" &&
    printf '%s\t%s\n' "$url" "$sent" > "$kept" 2> /dev/null
  out="${out%$'\n'*}"
  case "$code" in
    200) ;;
    401) printf 'torrents: Transmission asks for a name and a password (FZX_TORRENTS_AUTH=NAME:PASSWORD)\n' >&2; return 1 ;;
    403) printf 'torrents: Transmission refuses this address (Remote: its allowed addresses)\n' >&2; return 1 ;;
    *) printf 'torrents: Transmission answered %s at %s\n' "$code" "$url" >&2; return 1 ;;
  esac
  if [[ "$(command jq -r '.result' <<< "$out" 2> /dev/null)" != success ]]; then
    printf 'torrents: %s\n' "$(command jq -r '.result // "no answer"' <<< "$out" 2> /dev/null || printf 'not the answer of a Transmission')" >&2
    return 1
  fi
  command jq -c '.arguments' <<< "$out"
}

# torrents::get <fields, JSON list> [hash...]: those fields of the torrents (none named: all of them)
torrents::get() {
  local fields="$1"
  shift
  command jq -nc --argjson f "$fields" '{fields: $f} + (if $ARGS.positional == [] then {} else {ids: $ARGS.positional} end)' --args -- "$@" |
    torrents::rpc torrent-get -
}

torrents::source() {
  local tool data
  for tool in curl jq; do
    command -v "$tool" > /dev/null || { printf 'torrents: %s is not installed\n' "$tool" >&2; return 2; }
  done
  case "${FZX_MODE:-all}" in
    all | active | done) ;;
    *)
      printf 'torrents: unknown mode: %s\n' "$FZX_MODE" >&2
      return 2
      ;;
  esac
  data="$(torrents::get '["hashString","name","status","error","errorString","percentDone","metadataPercentComplete","recheckProgress",
    "leftUntilDone","sizeWhenDone","rateDownload","rateUpload","eta","uploadRatio","queuePosition","addedDate","downloadDir"]')" || return
  # the columns, for a view with a header row (FZX_SORT_HEADER, lib/header.sh)
  fzx::require header
  case "${FZX_SORT:-}" in name | size | ratio) tool="${FZX_SORT^^}" ;; *) tool="" ;; esac
  fzx::header_print 1 "$tool" "" 1 0 DONE 6 1 "" 0 0 SIZE 9 1 "" 0 0 DOWN 12 0 UP 12 0 LEFT 4 0 RATIO 6 1 "" 0 0 NAME 0 0
  command jq -r --arg mode "${FZX_MODE:-all}" --arg sort "${FZX_SORT:-queue}" "$TORRENTS_JQ"'
    [.torrents[] | select($mode == "all" or ($mode == "active" and (.status == 4 or .status == 6)) or ($mode == "done" and complete))]
    | (if $sort == "added" then sort_by(-.addedDate) elif $sort == "name" then sort_by(.name | ascii_downcase)
       elif $sort == "size" then sort_by(-.sizeWhenDone) elif $sort == "ratio" then sort_by(-.uploadRatio) else sort_by(.queuePosition) end)
    | .[] | [.hashString, state, percent, (.sizeWhenDone | size),
        (if .rateDownload > 0 then "↓ \(.rateDownload | size)/s" else "" end),
        (if .rateUpload > 0 then "↑ \(.rateUpload | size)/s" else "" end),
        (if .status == 4 then .eta | span else "" end),
        (if .uploadRatio >= 0 then "\(.uploadRatio * 100 | floor / 100)" else "" end),
        (.name | plain), ("\(.downloadDir)/\(.name)" | plain),
        (if .error == 1 or .error == 2 then .errorString // "" | plain | if . == "" then "tracker error" else . end else "" end)] | join("\t")' <<< "$data" |
    LC_ALL=C.UTF-8 awk -F'\t' -v OFS='\t' -v nocolor="${NO_COLOR:+x}" -v dim="${FZX_COLORS[dim]:-38;5;244}" \
      -v down="${FZX_COLORS[torrents_down]:-38;5;111}" -v up="${FZX_COLORS[torrents_up]:-38;5;114}" \
      -v off="${FZX_COLORS[torrents_stopped]:-38;5;244}" -v bad="${FZX_COLORS[torrents_error]:-38;5;203}" '
      BEGIN {
        split("downloading ↓ seeding ↑ paused ‖ done ✓ checking ↻ queued … error !", m, " ")
        for (i = 1; i in m; i += 2) icon[m[i]] = m[i + 1]
        hue["downloading"] = down; hue["seeding"] = hue["done"] = up; hue["error"] = bad
      }
      function c(code, t) { return nocolor != "" || t == "" ? t : "\033[" code "m" t "\033[0m" }
      # a tracker error (11) stops nothing, so the state stays and the message follows the name
      # the arrows are three bytes and one column, whatever this awk counts
      function pad(t, w,  n, bare) { bare = t; gsub(/↓|↑/, "x", bare); n = w - length(bare); return n > 0 ? sprintf("%" n "s", "") : "" }
      {
        h = ($2 in hue) ? hue[$2] : off
        print $1, c(h, icon[$2]) " " pad($3, 6) c(h, $3) "  " pad($4, 9) c(dim, $4) "  " c(down, $5) pad($5, 13) c(up, $6) pad($6, 13) \
          c(dim, $7) pad($7, 5) pad($8, 6) c(dim, $8) "  " $9 ($11 == "" ? "" : "  " c(bad, "! " $11)), $9, $10
      }' | fzx::glyphs_plain 2 | fzx::or_note 1 "$(case "${FZX_MODE:-all}" in
      active) echo "no torrent is downloading or seeding" ;;
      done) echo "no torrent is complete" ;;
      *) echo "no torrents in Transmission" ;;
    esac)"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "${FZX_ROOT:-$(dirname "${BASH_SOURCE[0]}")/../..}/lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" torrents
  torrents::source "$@"
}
