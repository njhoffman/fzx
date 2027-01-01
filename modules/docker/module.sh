#!/usr/bin/env bash
# docker: containers, images, volumes, networks and compose projects. `fzx -m docker[:images|:volumes
# |:networks|:compose]`. Enter prints the ids (volume and project names).

FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"

docker::opts() {
  # shellcheck disable=SC2034  # what a confirm names (lib/actions.sh)
  FZX_CONFIRM_ITEMS='{+3}' FZX_CONFIRM_ITEMS_FOR['prune']=-
  FZX_OPTS+=(
    --delimiter=$'\t'
    --with-nth=2
    --accept-nth=1
    --tiebreak=index
    --preview "$(fzx::cb preview '{s1}')"
    "--preview-window=down,55%,nohidden"
  )
  # ctrl-y: the name, not the id the docker commands take
  # shellcheck disable=SC2034  # read by lib/actions.sh
  FZX_ACTION_ARGS_FOR['copy']='{+3}'
  # and images by tag: by id, docker removes every tag and pull has none to go by
  # shellcheck disable=SC2034
  FZX_ACTION_ARGS_FOR['remove']='{+3}' FZX_ACTION_ARGS_FOR['pull']='{+3}'
}

fzx::module_main "$@"
