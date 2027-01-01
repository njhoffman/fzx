#!/usr/bin/env bash
# sandbox: try fzf's options and actions on a live fzf (`fzx -m sandbox`, inside tmux). A target fzf runs in a
# split beside this pane with --listen; enter on an option sets it there (live through its change-/toggle-
# action when fzf has one, else the target relaunches with every option set so far, its query and cursor
# kept), enter on an action sends it, and the events mode shows what the target fired. alt-e copies the
# options as a command line, alt-i changes what the target lists.

FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"

sandbox::opts() {
  # shellcheck disable=SC2034  # what a confirm names (lib/actions.sh)
  FZX_CONFIRM_ITEMS_FOR['reset']=-
  FZX_OPTS+=(
    --delimiter=$'\t'
    --with-nth=2
    --accept-nth=3
    --tiebreak=index
    --multi
    --preview "$(fzx::cb preview '{s1}')"
  )
}

fzx::module_main "$@"
