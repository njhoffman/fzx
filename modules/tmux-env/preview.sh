#!/usr/bin/env bash
# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh" || :

# tmux-env::preview [module args...] -- ID METADATA: what the row's metadata has, then the manual's text
tmux-env::preview() {
  tmux::args "$@" || return
  local id="${TMUX_IDS[0]:-}" metadata="${TMUX_IDS[1]:-}"
  [[ -n "$id" ]] || return 0
  [[ -n "$metadata" ]] || metadata='{}'
  tmux::reference preview "${FZX_MODE:-keys}" --identifier "$id" --metadata "$metadata"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  # shellcheck source=../../lib/core.sh
  declare -F fzx::require > /dev/null || source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" tmux-env
  tmux-env::preview "$@"
}
