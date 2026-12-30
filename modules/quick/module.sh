#!/usr/bin/env bash
# quick: one-off lists from config (FZX_QUICK in config.sh), each a mode: `fzx quick:NAME`. Enter prints the row
# (or FZX_QUICK_ACCEPT's field), alt-enter runs FZX_QUICK_RUN on each selected row.

FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"

# shellcheck disable=SC2034  # FZX_ACTION_ARGS, FZX_WORD_NTH, FZX_ID_NTHS: read by lib/actions.sh, lib/rows.sh, lib/opts.sh
quick::opts() {
  local name="${FZX_MODE:-}"
  [[ "${FZX_QUICK_DELIM[$name]:-}" == tab ]] && FZX_OPTS+=(--delimiter=$'\t')
  # enter prints the field named, else the whole row; a completion (fzx rows) inserts the same
  if [[ "${FZX_QUICK_ACCEPT[$name]:-}" =~ ^-?[0-9]*(\.\.-?[0-9]*)?$ && -n "${FZX_QUICK_ACCEPT[$name]:-}" ]]; then
    FZX_OPTS+=("--accept-nth=${FZX_QUICK_ACCEPT[$name]}")
  else
    FZX_WORD_NTH=1..
  fi
  # the fields naming a row, so the cursor and the marks stay on it across screens (default the accept field)
  local id="${FZX_QUICK_ID[$name]:-${FZX_QUICK_ACCEPT[$name]:-}}"
  [[ "$id" =~ ^-?[0-9]+(\.\.-?[0-9]*)?(,-?[0-9]+(\.\.-?[0-9]*)?)*$ ]] && FZX_ID_NTHS["$name"]="$id"
  [[ "${FZX_QUICK_HEADER_LINES[$name]:-}" =~ ^[1-9][0-9]*$ ]] && FZX_OPTS+=("--header-lines=${FZX_QUICK_HEADER_LINES[$name]}")
  FZX_OPTS+=(--tiebreak=index)
  [[ -n "${FZX_QUICK_PREVIEW[$name]:-}" ]] && FZX_OPTS+=(--preview "$(fzx::cb preview '{}')")
  # the whole rows: the commands take their fields themselves ({N})
  FZX_ACTION_ARGS='{+}'
}

fzx::module_main "$@"
