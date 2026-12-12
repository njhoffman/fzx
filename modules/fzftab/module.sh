#!/usr/bin/env bash
# fzftab: fzf-tab's group colors (~/.shell's fzf-tab-colors.tsv): the name patterns and their colors, the cycle
# of colors for the other groups, every group name fzf-tab has met with the color it gets (* on names
# something else uses: the preview, fzf-tab's group order, an fzx source), and the command lines whose lists
# fzx modules draw. `fzx -m fzftab[:cycle|:seen|:sources]`. Enter changes a color in the value picker
# (colors:pick), alt-n adds a pattern from the query (or a cycle color), alt-x removes, alt-up/alt-down
# order; edits wait until alt-k saves them, and open shells read the file at their next prompt.

FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"

fzftab::opts() {
  FZX_OPTS+=(
    --delimiter=$'\t'
    --with-nth=2
    --accept-nth=1
    --tiebreak=index
    --preview "$(fzx::cb preview '{1}' '{3}' '{4}')"
    "--preview-window=right,50%,nohidden"
  )
  fzx::in_session || return 0
  # every mode: fzx switches modes in place, keeping the launch's binds; the transform reads the mode
  fzx::bind enter "transform:$(fzx::cb transform edit '{1}' '{3}' '{4}')" \
    "groups, cycle: change the color in the value picker; seen: give the name a color of its own"
  fzx::bind alt-n "transform:$(fzx::cb transform new)" \
    "groups: a new pattern, the query as a zsh glob (*name*); cycle: one more color, at the end"
}

fzx::module_main "$@"
