#!/usr/bin/env bash
# fzftab: fzf-tab's group colors and settings (~/.shell's fzf-tab-colors.tsv): the name patterns and their colors,
# the cycle of colors for the other groups, the global color roles, fzf-tab's settings, every group name fzf-tab
# has met with the color it gets (* on names something else uses: the preview, fzf-tab's group order, an fzx
# source), and the command lines whose lists fzx modules draw.
# `fzx -m fzftab[:colors|:settings|:seen|:sources]`. Enter changes a color in the value picker
# (colors:pick) or a setting in its values list (fzftab:values), alt-e a pattern's or cycle color's second color
# (alt-E clears it), alt-N adds a pattern from the query (a cycle color without one), alt-x removes, alt-up/alt-down
# order; edits wait until alt-s saves them, and open shells read the file at their next prompt.

FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"

fzftab::opts() {
  # shellcheck disable=SC2034  # what a confirm names (lib/actions.sh)
  FZX_CONFIRM_ITEMS_FOR['revert']=-
  FZX_OPTS+=(
    --delimiter=$'\t'
    --with-nth=2
    --accept-nth=1
    --tiebreak=index
    --preview "$(fzx::cb preview '{s1}' '{3}' '{4}' '{5}' '{6}')"
    "--preview-window=right,50%,nohidden"
  )
  fzx::in_session || return 0
  # the values list, a child of settings: its own enter, and several values for a setting that takes them
  if [[ "${FZX_MODE:-}" == values ]]; then
    FZX_OPTS+=(--multi)
    fzx::bind enter "transform:$(fzx::cb transform value '{+1}')" \
      "set the setting to the marked values (or this one); with a query, to what you typed"
    fzftab::_values_header
    return 0
  fi
  # every mode: fzx switches modes in place, keeping the launch's binds; the transform reads the mode
  fzx::bind enter "transform:$(fzx::cb transform edit '{1}' '{3}' '{4}')" \
    "colors: change the color in the value picker; settings: choose the value; seen: give the name a color of its own"
  fzx::bind "${FZX_KEYS[fzftab.new]:-alt-N}" "transform:$(fzx::cb transform new)" \
    "colors: a new group pattern, the query as a zsh glob (*name*); with no query, one more cycle color, at the end"
  fzx::bind "${FZX_KEYS[fzftab.edit2]:-alt-e}" "transform:$(fzx::cb transform edit2 '{1}' '{5}' '{6}')" \
    "colors: a group's second color (the words after the first of a multi-word name) in the value picker"
}

# fzftab::_values_header: the values list's header: the setting, its value and how to give your own
fzftab::_values_header() {
  local i key="" value="" kind
  for ((i = 0; i < ${#FZX_ARGS[@]}; i++)); do
    case "${FZX_ARGS[i]}" in
      --key) key="${FZX_ARGS[i + 1]:-}" ;;
      --value) value="${FZX_ARGS[i + 1]:-}" ;;
    esac
  done
  kind="$(fzftab::setting "${key#set:}" | cut -f2)"
  case "$kind" in
    any) kind="tab marks several" ;;
    one) kind="one of them" ;;
    *) kind="type your own" ;;
  esac
  local unset
  unset="$(fzftab::live | awk -F'\t' -v n="${key#set:}" '$1 == n { print $2 " (set in zsh)"; exit }')"
  [[ -n "$unset" ]] || unset="(fzf-tab's default)"
  FZX_OPTS+=("--header=${key#set:}: ${value:-$unset}  $kind, enter sets it")
}

fzx::module_main "$@"
