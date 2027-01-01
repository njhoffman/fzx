#!/usr/bin/env bash
# clipboard: what you copied, what fzx pasted, and what each clipboard holds.
# The history of what you copied, and what each clipboard holds now, on top of clipd (~/.shell), which
# records and routes the copies, and what fzx pasted into a pane. `fzx -m clipboard[:pastes|:now]`. Enter copies an entry again and leaves, ctrl-y stays, alt-v
# pastes into the pane fzx was opened from, alt-Y copies as one line, ctrl-e edits first, alt-O opens its links, alt-s
# keeps it as a snippet, alt-x forgets it.

FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"

clipboard::opts() {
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
