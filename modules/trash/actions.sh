#!/usr/bin/env bash
# trash actions on the selected .trashinfo files

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# trash::_delete <infos...>: each item and its record, for good. Only what trash-list has now, and only where the record
# says it is, files/NAME beside info/NAME.trashinfo
trash::_delete() {
  local info file name list rc=0
  list="$(trash::json)" || return
  for info; do
    # shellcheck disable=SC2016
    file="$(command jq -r --arg i "$info" '.items[] | select(.info == $i) | .file' <<< "$list")"
    name="${info##*/}"
    if [[ -z "$file" || "$name" != ?*.trashinfo || "${info%/*}" != */info || "$file" != "${info%/info/*}/files/${name%.trashinfo}" ]]; then
      printf 'trash: not in the trash: %s\n' "$info" >&2
      rc=1
      continue
    fi
    # the record goes last: a failed removal keeps the item listed
    command rm -rf -- "$file" && command rm -f -- "$info" || rc=1
  done
  return "$rc"
}

# trash::action <name> [infos...]
trash::action() {
  local action="${1:-}" info ids=() rc=0 path paths=()
  shift
  for info; do [[ -n "$info" ]] && ids+=("$info"); done
  ((${#ids[@]})) || [[ "$action" == empty ]] || return 0
  case "$action" in
    restore) command trash-restore --id "${ids[@]}" || rc=$? ;;
    restore-here) command trash-restore --to "$PWD" --id "${ids[@]}" || rc=$? ;;
    copy)
      fzx::require builtin
      # the ones still there; with none, the clipboard keeps what it has
      for info in "${ids[@]}"; do
        path="$(trash::item "$info" | command jq -r '.path // empty')"
        if [[ -n "$path" ]]; then paths+=("$path"); else printf 'trash: nothing to copy: the item is gone\n' >&2; rc=1; fi
      done
      ((${#paths[@]} == 0)) || printf '%s\n' "${paths[@]}" | fzx::clip || rc=$?
      return "$rc"
      ;;
    delete) trash::_delete "${ids[@]}"; return ;;
    empty) command trash-empty || rc=$? ;;
    *)
      printf 'trash: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac
  # on the terminal: what went wrong stays until a key
  ((rc == 0)) || fzx::pause "$rc"
  return "$rc"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" trash
  trash::action "$@"
}
