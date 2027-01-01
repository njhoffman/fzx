#!/usr/bin/env bash
# fonts actions: copy the families' font files, open the folder of each sample file

# shellcheck source=./preview.sh
source "$(dirname "${BASH_SOURCE[0]}")/preview.sh"

# fonts::action <action> <family...> (folder: the sample files)
fonts::action() {
  local action="${1:-}" a out=() rc=0
  shift
  case "$action" in
    copy-files)
      fzx::require builtin
      for a; do
        [[ -n "$a" ]] || continue
        mapfile -t -O "${#out[@]}" out < <(command fc-list --format '%{file}\n' "$(fonts::_pattern "$a")" 2> /dev/null)
      done
      # a collection (.ttc) or a variable font is one file with many faces
      mapfile -t out < <(printf '%s\n' "${out[@]}" | awk 'NF' | LC_ALL=C sort -u)
      ((${#out[@]})) || return 0
      printf '%s\n' "${out[@]}" | fzx::clip
      ;;
    folder)
      local opened=0
      fzx::require builtin
      for a; do
        [[ -f "$a" ]] || continue
        if fzx::spawn -w 10 xdg-open "${a%/*}"; then opened=$((opened + 1)); else rc=1; fi
      done
      ((opened || rc)) || { printf 'fonts: no font file to open the folder of\n' >&2; return 1; }
      return "$rc"
      ;;
    *)
      printf 'fonts: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" fonts
  fonts::action "$@"
}
