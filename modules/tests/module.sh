#!/usr/bin/env bash
# tests: the test runs test-progress keeps (~/.shell/scripts/test-progress), across projects.
# `fzx -m tests[:projects|:failures|:timeline]`. Enter shows a run: an active one's tmux pane, a finished one
# replayed in place (test-progress watch -r bar --hold); ctrl-e opens a failing test at its line (a run: its
# project's directory); alt-R reruns the project's tests in a new tmux window, alt-l pages the output log, alt-x
# stops an active run, alt-D opens the dashboard of active runs, alt-F follows the project's runs in a split.
# While a run is going the list reloads by itself.

FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"

tests::opts() {
  FZX_OPTS+=(
    --delimiter=$'\t'
    --with-nth=2
    --accept-nth=3
    --tiebreak=index
    # a run is its directory (a failure: with its number), so the timed reload keeps the focus on it
    "--id-nth=1"
    --preview "$(fzx::cb preview '{1}')"
    "--preview-window=right,50%,nohidden"
  )
  # shellcheck disable=SC2034  # read by lib/actions.sh
  FZX_ACTION_ARGS_FOR['copy']='{+3}'
  # shellcheck disable=SC2034  # read by lib/actions.sh (the actions menu's enter row)
  FZX_ENTER_DESC="print the runs (PROJECT/ID, what test-progress show and watch take)"
}

fzx::module_main "$@"
