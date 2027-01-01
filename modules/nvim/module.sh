#!/usr/bin/env bash
# nvim: the buffers of every running Neovim, and its recent files.
# The buffers of every running Neovim, the instances themselves, and nvim's recent files. `fzx -m nvim
# [:instances|:oldfiles]`. Enter goes to the buffer, in the pane its nvim is in (oldfiles: opens the file).

FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"

nvim::opts() {
  FZX_OPTS+=(
    --delimiter=$'\t'
    --with-nth=2
    --accept-nth=3
    --tiebreak=index
    --preview "$(fzx::cb preview '{s1}' '{3}' '{4}' '{5}')"
    "--preview-window=down,55%,nohidden"
  )
  # ctrl-y: the path (instances: the directory), not the pid:buffer id
  # shellcheck disable=SC2034  # read by lib/actions.sh
  FZX_ACTION_ARGS_FOR['copy']='{+3}'
}

fzx::module_main "$@"
