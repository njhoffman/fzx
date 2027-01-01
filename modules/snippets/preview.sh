#!/usr/bin/env bash
# snippets preview: the snippet's name, then the text as it is

# shellcheck source=./actions.sh
source "$(dirname "${BASH_SOURCE[0]}")/actions.sh"

# snippets::preview <id>
snippets::preview() {
  local id="${1:-}" f b=$'\e[1m' r=$'\e[0m'
  [[ -n "${NO_COLOR:+x}" ]] && b="" r=""
  [[ -n "$id" ]] || return 0
  snippets::_file "$id" f 2> /dev/null || return 0
  printf '%s%s%s\n\n' "$b" "$(< "${f%/value}/name")" "$r"
  # text from anywhere: no escape in it reaches the terminal
  LC_ALL=C tr -d '\000-\010\013-\037\177' < "$f" | LC_ALL=C sed 's/\xc2[\x80-\x9f]//g'
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" snippets
  snippets::preview "$@"
}
