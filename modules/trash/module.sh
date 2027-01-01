#!/usr/bin/env bash
# trash: what the trash of every volume holds, on top of ~/.shell's trash-list and trash-restore. `fzx -m trash`. Enter
# puts an item back where it was, ctrl-y copies its path, alt-x deletes it for good; the preview shows what it holds.

FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"

trash::opts() {
  # the ids are numbers: the note names the row
  # shellcheck disable=SC2034  # read by lib/actions.sh
  FZX_NOTE_ITEMS_FOR['copy']='{+2}'
  # shellcheck disable=SC2034  # what a confirm names (lib/actions.sh)
  FZX_CONFIRM_ITEMS='{+3}'
  FZX_OPTS+=(
    --delimiter=$'\t'
    --with-nth=2
    --accept-nth=1
    --tiebreak=index
    --preview "$(fzx::cb preview '{s1}')"
  )
}

fzx::module_main "$@"
