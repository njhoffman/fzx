#!/usr/bin/env bash
# snippets: named snippets you keep.
# Texts kept under a name (lib/snippets.sh). `fzx -m snippets`. Enter prints the text (from the M-o popup, pastes it into
# the pane), ctrl-y copies it, ctrl-e edits it, alt-N adds a snippet, alt-R renames, alt-x removes. The clipboard
# module's alt-s keeps a copy or a paste as one.

FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"

# shellcheck disable=SC2034  # FZX_ACTION_ARGS*: read by lib/actions.sh
snippets::opts() {
  # the ids are numbers: the note names the row
  # shellcheck disable=SC2034  # read by lib/actions.sh
  FZX_NOTE_ITEMS_FOR['copy']='{+2}'
  # shellcheck disable=SC2034  # what a confirm names (lib/actions.sh)
  FZX_CONFIRM_ITEMS='{+2}'
  FZX_OPTS+=(
    --delimiter=$'\t'
    --with-nth=2
    --accept-nth=1
    --tiebreak=index
    --preview "$(fzx::cb preview '{s1}')"
  )
  # new takes no rows: fzf runs no command naming one ({+1}) on an empty list
  FZX_ACTION_ARGS_FOR['new']='{q}'
}

fzx::module_main "$@"
