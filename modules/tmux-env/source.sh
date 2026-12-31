#!/usr/bin/env bash
# tmux-env source: "id<TAB>display<TAB>metadata<TAB>name" rows, by reference.py of the tmux module, whose arguments and
# colors these are too. Mode from $FZX_MODE (default keys).

# the reference lists' options, which tmux::args takes only here
# shellcheck disable=SC2034  # read by tmux::args
TMUX_ENV=1
# shellcheck source=../tmux/source.sh
source "$(dirname "${BASH_SOURCE[0]}")/../tmux/source.sh" || :

# tmux-env::source [args...]: the options of one kind (styles, formats, status, hooks) when the kind toggle has one; with
# no toggles set (a run of this script alone) --kind does
tmux-env::source() {
  local kind="" t rows
  tmux::args "$@" || return
  for t in ${FZX_TOGGLES:-}; do [[ "$t" == kind=* ]] && kind="${t#*=}"; done
  # the last --kind wins: the toggle over the argument it started from
  [[ -z "${FZX_TOGGLES+set}" ]] || TMUX_REFERENCE_ARGS+=(--kind "${kind:-all}")
  local none="nothing to list: the toggles leave nothing"
  [[ "$kind" == hooks && " ${FZX_TOGGLES:-} " != *" empty "* ]] && none="no hook is set here: the empty toggle lists them all"
  case "${FZX_MODE:-keys}" in
    keys | commands | variables | options)
      # whole, then out: a list that failed is not an empty one
      rows="$(tmux::reference list "${FZX_MODE:-keys}")" || return
      if [[ -n "$rows" ]]; then printf '%s\n' "$rows"; else fzx::note_row 1 "$none"; fi
      ;;
    *) printf 'tmux-env: unknown mode: %s\n' "$FZX_MODE" >&2; return 2 ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" tmux-env
  tmux-env::source "$@"
}
