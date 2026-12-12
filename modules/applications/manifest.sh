#!/usr/bin/env bash
# applications menu entry, where a desktop entry directory exists

applications::manifest() {
  fzx::entry applications "Applications (desktop entries)"
}

applications::applicable() {
  [[ -d /usr/share/applications || -d "${XDG_DATA_HOME:-$HOME/.local/share}/applications" ]]
}

# applications::summary <target>: how many entries the list shows (not the desktop files: the spec hides many, and
# a user's file overrides the system's of the same id)
applications::summary() {
  local n
  # shellcheck source=./source.sh
  source "$(dirname "${BASH_SOURCE[0]}")/source.sh" || :
  n="$(FZX_MODE=apps FZX_TOGGLES="" applications::source | wc -l)"
  printf '%s\n' "$(fzx::plural "${n// /}" entry entries)"
}

# the summaries are cached once for every directory: they describe the machine, not the directory
applications::summary_global() { :; }
