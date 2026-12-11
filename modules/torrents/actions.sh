#!/usr/bin/env bash
# torrents actions, on torrents' hashes
# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# torrents::_do <method> <extra arguments, JSON> <hash...>
torrents::_do() {
  local method="$1" extra="$2"
  shift 2
  command jq -nc --argjson x "$extra" '$x + {ids: $ARGS.positional}' --args -- "$@" | torrents::rpc "$method" - > /dev/null
}

# torrents::_names <hash...>: their names, a comma between
torrents::_names() {
  torrents::get '["name"]' "$@" | command jq -r "$TORRENTS_JQ"'[.torrents[].name | plain] | join(", ")'
}

# torrents::_toggle <hash...>: the paused ones resume, the others pause
torrents::_toggle() {
  local data paused running rc=0
  data="$(torrents::get '["hashString","status"]' "$@")" || return
  mapfile -t paused < <(command jq -r '.torrents[] | select(.status == 0).hashString' <<< "$data")
  mapfile -t running < <(command jq -r '.torrents[] | select(.status != 0).hashString' <<< "$data")
  if ((${#paused[@]})); then torrents::_do torrent-start '{}' "${paused[@]}" || rc=$?; fi
  if ((${#running[@]})); then torrents::_do torrent-stop '{}' "${running[@]}" || rc=$?; fi
  return "$rc"
}

# torrents::_remove <delete their files: true or false> <hash...>: after a question naming them
torrents::_remove() {
  local with="$1" names what="Remove from Transmission (the files stay):"
  shift
  [[ "$with" == true ]] && what="Remove AND DELETE THE DOWNLOADED FILES of:"
  names="$(torrents::_names "$@")" || return
  [[ -n "$names" ]] || { printf 'torrents: not there any more (reload)\n' >&2; return 1; }
  fzx::require builtin
  fzx::confirm "$what" "$names" || return 0
  torrents::_do torrent-remove "{\"delete-local-data\": $with}" "$@"
}

# torrents::add <magnet link, URL or .torrent file>: what it made of it
torrents::add() {
  local what="$1" out
  # shellcheck disable=SC2088  # a ~ as it was typed
  [[ "$what" == "~/"* ]] && what="$HOME/${what:2}"
  case "$what" in
    magnet:* | http://* | https://*) out="$(command jq -nc --arg f "$what" '{filename: $f}' | torrents::rpc torrent-add -)" || return ;;
    *)
      [[ -f "$what" ]] || { printf 'torrents: not a magnet link, a URL or a file: %s\n' "$what" >&2; return 1; }
      out="$(command jq -nc --rawfile m <(base64 < "$what" | tr -d '\n') '{metainfo: $m}' | torrents::rpc torrent-add -)" || return
      ;;
  esac
  command jq -r "$TORRENTS_JQ"'if has("torrent-duplicate") then "already there: \(.["torrent-duplicate"].name | plain)"
    else "added: \(.["torrent-added"].name | plain)" end' <<< "$out"
}

# torrents::action <action> [hash...]
torrents::action() {
  local action="${1:-}" line rc=0
  shift
  if [[ "$action" == add ]]; then
    fzx::require ask
    fzx::ask "$FZX_STATE_DIR/torrents/added" "magnet link, URL or .torrent file:" line || return 0
    torrents::add "$line" || rc=$?
    [[ ! -t 1 ]] || sleep "${FZX_NOTIFY_SECONDS:-2}"
    return "$rc"
  fi
  (($#)) || return 0
  case "$action" in
    toggle) torrents::_toggle "$@" ;;
    start) torrents::_do torrent-start '{}' "$@" ;;
    stop) torrents::_do torrent-stop '{}' "$@" ;;
    verify) torrents::_do torrent-verify '{}' "$@" ;;
    announce) torrents::_do torrent-reannounce '{}' "$@" ;;
    remove) torrents::_remove false "$@" ;;
    delete) torrents::_remove true "$@" ;;
    magnet)
      line="$(torrents::get '["magnetLink"]' "$@" | command jq -r '.torrents[].magnetLink')" || return
      fzx::require builtin
      fzx::clip <<< "$line"
      ;;
    *)
      printf 'torrents: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "${FZX_ROOT:-$(dirname "${BASH_SOURCE[0]}")/../..}/lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" torrents
  torrents::action "$@"
}
