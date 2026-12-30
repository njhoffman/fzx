#!/usr/bin/env bash
# repl: a filter (jq, yq, awk, sed, grep, a shell pipeline) typed into the query and run over a file or piped
# input as you type, its output in the preview. Enter prints the output, alt-enter the command line.

FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"

# shellcheck disable=SC2034  # FZX_ACTION_ARGS_FOR, FZX_WORD_NTH: read by lib/actions.sh and lib/rows.sh
repl::opts() {
  local mode="${FZX_MODE:-jq}" in="" file="" qin qfile
  repl::input in "${FZX_ARGS[@]}" || :
  # the command line names a file given, not fzx's spool of piped input
  [[ -n "$in" && "$in" != "${FZX_SESSION_DIR:-/nonexistent}/stdin" ]] && file="$in"
  printf -v qin '%q' "$in"
  printf -v qfile '%q' "$file"
  FZX_OPTS+=(
    --delimiter=$'\t'
    --with-nth=2..
    --no-multi
    --tiebreak=index
    "--query=${FZX_REPL_QUERY[$mode]-}"
    --preview "$(fzx::cb preview '{q}' "$qin")"
  )
  # each tool its own past filters: alt-up and alt-down step through them (ctrl-p and ctrl-n, fzf's own history
  # keys, are fzx's reserved keys)
  if [[ "${FZX_HISTORY:-1}" == 1 ]]; then
    FZX_OPTS+=("--history=$FZX_STATE_DIR/history/repl-$mode")
    fzx::bind "${FZX_KEYS[repl.history_prev]:-alt-up}" prev-history "the previous filter (this mode's history)"
    fzx::bind "${FZX_KEYS[repl.history_next]:-alt-down}" next-history "the next filter"
  fi
  # a list of paths or lines, not completion words
  FZX_WORD_NTH=none
  # jq and yq: typing narrows the paths; the others list the input for reference, and the query is the filter
  [[ "$mode" == jq || "$mode" == yq ]] || FZX_OPTS+=(--disabled)
  if fzx::in_session; then
    case "$mode" in
      jq | yq)
        fzx::bind "${FZX_KEYS[repl.path]:-tab}" "transform:$(fzx::cb transform path '{1}')" "the focused path into the query"
        ;;
      sh)
        fzx::bind "${FZX_KEYS[repl.run]:-alt-e}" "transform:$(fzx::cb transform run '{q}' "$qin")" \
          "run the pipeline over the input"
        ;;
    esac
  fi
  FZX_ACTION_ARGS_FOR['result']="{q} $qin"
  FZX_ACTION_ARGS_FOR['command']="{q} $qin $qfile"
}

fzx::module_main "$@"
