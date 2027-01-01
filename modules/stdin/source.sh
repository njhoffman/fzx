#!/usr/bin/env bash
# stdin source: the piped lines as rows without an id ("<TAB>line"); under fzx from the session's spool
# (lib/stdin.sh), run on its own from stdin

stdin::source() {
  fzx::require stdin
  if fzx::in_session && fzx::stdin_on; then
    fzx::stdin_source
  else
    fzx::stdin_rows_plain | fzx::or_note 1 "nothing piped in: COMMAND | fzx"
  fi
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  # shellcheck source=../../lib/core.sh
  source "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../../lib/core.sh"
  FZX_STANDALONE=1
  stdin::source "$@"
fi
