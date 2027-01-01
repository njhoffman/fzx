#!/usr/bin/env bash
# tmux-env: how tmux is set up: its key bindings, options (styles, formats and hooks among them), format variables and
# commands, each with the manual's text in the preview.
# `fzx -m tmux-env[:keys|:options|:variables|:commands] [--pane %N] [--table T[,T]] [--kind styles|formats|status|hooks]
# [--option-scope S] [--user-only | --builtin-only] [--options-file F] [--data-file F]`. Enter prints the row's text.
FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"

# shellcheck disable=SC2034  # consumed by lib/actions.sh
tmux-env::opts() {
  # fzf's popup/split can change TMUX_PANE; preserve the invoking pane for callbacks.
  export FZX_TMUX_PANE="${FZX_TMUX_PANE:-${TMUX_PANE:-}}"
  tmux::args "${FZX_ARGS[@]}" || return
  local args=""
  ((${#FZX_ARGS[@]})) && printf -v args '%q ' "${FZX_ARGS[@]}"
  args+="--"
  FZX_OPTS+=(
    --delimiter=$'\t' --with-nth=2 --accept-nth=1 --tiebreak=index --multi
    --preview "$(fzx::cb preview "$args" '{s1}' '{3}')"
    '--preview-window=right,60%,nohidden'
  )
  FZX_ACTION_ARGS="$args {+s1}"
  # run reads the key row's metadata (table, key, command), the row under the cursor
  FZX_ACTION_ARGS_FOR['run']="$args {3}"
  FZX_ACTION_ARGS_FOR['copy']='{+4}'
}

fzx::module_main "$@"
