#!/usr/bin/env bash
# quick menu entries: one per list in FZX_QUICK whose tools are installed

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

quick::manifest() {
  local name
  while IFS= read -r name; do
    fzx::entry "quick:$name" "${FZX_QUICK[$name]:-$name}"
  done < <(quick::names)
}

quick::applicable() {
  quick::usable "${1#quick:}"
}
