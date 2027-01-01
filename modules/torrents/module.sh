#!/usr/bin/env bash
# torrents: Transmission's torrents, over its web API. `fzx -m torrents[:active|:done]`. Enter pauses or resumes.

FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"

torrents::opts() {
  FZX_OPTS+=(
    --delimiter=$'\t'
    --with-nth=2
    --accept-nth=1
    --tiebreak=index
    --preview "$(fzx::cb preview '{s1}')"
    "--preview-window=down,55%,nohidden"
  )
  # ctrl-y: the name, not the hash
  # shellcheck disable=SC2034  # read by lib/actions.sh
  FZX_ACTION_ARGS_FOR['copy']='{+3}'
  if fzx::in_session; then
    fzx::bind "${FZX_KEYS[torrents.files]}" "transform:$(fzx::cb nav goto files '{4}')" "browse the download (its directory) in files"
  fi
}

fzx::module_main "$@"
