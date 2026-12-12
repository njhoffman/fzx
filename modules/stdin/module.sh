#!/usr/bin/env bash
# stdin: piped lines no module recognises (`cmd | fzx`, lib/stdin.sh): the lines as they came, the whole of the
# line under the cursor in the preview (hidden until toggled), enter prints the selection like fzf.

FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"

# shellcheck disable=SC2034  # FZX_ACTION_ARGS_FOR: read by lib/opts.sh
stdin::opts() {
  FZX_OPTS+=(
    --delimiter=$'\t'
    --with-nth=-1
    --accept-nth=-1
    --multi
    --preview "$(fzx::cb preview '{-1}')"
    "--preview-window=down,30%,wrap,hidden"
  )
  # ctrl-y copies the lines (rows have no id)
  FZX_ACTION_ARGS_FOR['copy']='{+-1}'
}

fzx::module_main "$@"
