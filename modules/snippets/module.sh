#!/usr/bin/env bash
# snippets: named snippets you keep, and the paste history (what capture's and the tmux module's paste
# actions sent; lib/snippets.sh). `fzx -m snippets[:history]`. Enter prints the text (from the M-o popup,
# pastes it into the pane), ctrl-y copies it, ctrl-e edits it, alt-N adds a snippet, alt-s keeps a history
# entry as one, alt-R renames, alt-x removes.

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
