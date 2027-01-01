#!/usr/bin/env bash
# trash preview: where and when it was deleted, then what it holds, as the files module shows it

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# trash::preview <info>
trash::preview() {
  local json path deleted size volume file now=""
  [[ -n "${1:-}" ]] || return 0
  fzx::require pv preview
  # every volume is read for a list: the one on screen has this item, unless the row is from elsewhere
  json="$(trash::item "$1" fzx::stored trash trash::json)"
  [[ -n "$json" ]] || json="$(trash::item "$1")"
  [[ -n "$json" ]] || return 0
  IFS=$'\037' read -r path deleted size volume file < <(command jq -r '[.path, (.deleted | sub("T"; " ")), .size, .volume, .file] | map(tostring | gsub("[\\x00-\\x1e\\n]"; " ")) | join("\u001f")' <<< "$json")
  [[ ! -e "$path" ]] || now="something is there again"
  fzx::pv_title "${path##*/}" "$deleted"
  fzx::pv_kv from "${path%/*}/" now "$now" size "$(numfmt --to=iec "$size" 2> /dev/null || printf '%s' "$size")" volume "$volume"
  printf '\n'
  if [[ -e "$file" || -L "$file" ]]; then fzx::preview_path "$file"; else printf 'its file is gone: only the record is left\n'; fi
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" trash
  trash::preview "$@"
}
