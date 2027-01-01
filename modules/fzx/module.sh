#!/usr/bin/env bash
# fzx: fzx's own records. `fzx -m fzx:history`: the screens left, one per session tree, newest first; enter opens one
# again with its mode, arguments, toggles, sort, query and layout, the cursor and selection put back (lib/snapshot.sh).
# Its functions are fzx::<hook> (fzx::source, fzx::preview, ...): lib/ keeps those names free (test/snapshot.bats).

FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"

fzx::opts() {
  # shellcheck disable=SC2034  # what a confirm names (lib/actions.sh)
  FZX_CONFIRM_ITEMS='{+2..}'
  FZX_OPTS+=(
    --delimiter=$'\t'
    --with-nth=2..
    --accept-nth=1
    --no-sort
    --preview "$(fzx::cb preview '{s1}')"
  )
  if [[ "$FZX_MODE" == times || "$FZX_MODE" == stats ]]; then
    FZX_OPTS+=(--header-lines=1 "--preview-window=right,55%,nohidden")
  else
    FZX_OPTS+=("--preview-window=right,45%,nohidden")
  fi
  if fzx::in_session; then
    fzx::bind enter "transform:$(fzx::cb transform open '{1}')" \
      "history: open the entry again, cursor and selection put back; times, stats: open the module"
  fi
}

fzx::module_main "$@"
