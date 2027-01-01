#!/usr/bin/env bash
# audit: the audit CLI's tasks, findings, inventories and history. Each list is audit's own --fzf lines, from
# what it saved about this machine.
# `fzx -m audit[:MODE]`: tasks, findings, repos, scripts, bins, runtimes, configs, runs, fixes.
# Enter prints the refs (task ids, paths, names) audit's commands take.

FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"

# shellcheck disable=SC2034  # FZX_ACTION_ARGS_FOR: read by lib/actions.sh
audit::opts() {
  FZX_OPTS+=(
    --delimiter=$'\t'
    --with-nth=3
    --accept-nth=2
    --tiebreak=index
    --preview "$(fzx::cb preview '{s1}' '{3}')"
    "--preview-window=down,45%,nohidden"
  )
  # copy the refs, not the mode:ref ids
  FZX_ACTION_ARGS_FOR['copy']='{+2}'
}

fzx::module_main "$@"
