#!/usr/bin/env bash
# notifications: what notifyd showed and what is open now. `fzx -m notifications[:open]`. Enter shows a closed one again
# (open: does what clicking it does), ctrl-y copies its text, alt-O opens its links, alt-h hides its program's for a
# while, alt-m pauses them all, alt-x forgets or closes it, alt-u puts back what was forgotten.

FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"

notifications::opts() {
  # the ids are numbers: the note names the row
  # shellcheck disable=SC2034  # read by lib/actions.sh
  FZX_NOTE_ITEMS_FOR['copy']='{+2}'
  # shellcheck disable=SC2034  # what a confirm names (lib/actions.sh)
  FZX_CONFIRM_ITEMS='{+3}'
  # shellcheck disable=SC2034
  FZX_CONFIRM_ITEMS_FOR['clear']=-
  FZX_OPTS+=(
    --delimiter=$'\t'
    --with-nth=2
    --accept-nth=1
    --tiebreak=index
    --preview "$(fzx::cb preview '{s1}')"
  )
}

fzx::module_main "$@"
