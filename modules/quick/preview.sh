#!/usr/bin/env bash
# quick preview: the list's FZX_QUICK_PREVIEW command with the row filled in ({} and {N}, shell-quoted)

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# quick::preview <row>
quick::preview() {
  local cmd
  [[ -n "${FZX_QUICK_PREVIEW[${FZX_MODE:-}]:-}" ]] || return 0
  quick::fill "${FZX_QUICK_PREVIEW[$FZX_MODE]}" "${1-}" cmd
  quick::exec "$cmd" < /dev/null 2>&1
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" quick
  quick::preview "$@"
}
