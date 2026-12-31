#!/usr/bin/env bash
# ps: process viewer. Run through `fzx -m ps[:mode] [--ppid PID]` or directly as `modules/ps/module.sh`
# (mode from $FZX_MODE).

FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"

ps::opts() {
  # shellcheck disable=SC2034  # what a confirm names (lib/actions.sh)
  FZX_CONFIRM_ITEMS='{+}'
  FZX_OPTS+=(
    --header-lines=1
    --accept-nth=1
    --preview "$(fzx::cb preview '{1}')"
    "--preview-window=down,40%,nohidden"
  )
  # the forest only reads correctly in input order
  [[ "$FZX_MODE" == tree ]] && FZX_OPTS+=(--no-sort)
  # top: rerun the source on a timer; reload-sync keeps the old rows until the new ones are in (no flicker),
  # and --track (with FZX_ID_NTH) keeps the cursor and the selection on the same pids as the rows reorder
  if [[ "$FZX_MODE" == top ]]; then
    [[ -n "${FZX_SPINNER:-}" ]] || FZX_OPTS+=(--no-spinner)
    FZX_OPTS+=(--track --bind "every(${FZX_PS_TOP_INTERVAL:-2}):reload-sync($(fzx::cb source))")
  fi
  if fzx::in_session; then
    fzx::bind "${FZX_KEYS[ps.children]}" "transform:$(fzx::cb nav goto ps --ppid '{1}')" \
      "open the children of the process under the cursor"
    fzx::bind "${FZX_KEYS[ps.files]}" "transform:$(fzx::cb nav goto network:files --pid '{1}')" \
      "the open files of the process under the cursor (lsof)"
  fi
}

fzx::module_main "$@"
