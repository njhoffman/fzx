#!/usr/bin/env bash
# trash menu entry, where ~/.shell's trash-list is (trash-cli's has no --json)

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

trash::manifest() {
  fzx::entry trash "Deleted files: restore or delete for good"
}

trash::applicable() { trash::has; }

trash::summary() {
  trash::json | command jq -r '"\(.items | length)\t\([.items[].size] | add // 0)"' | {
    IFS=$'\t' read -r n size || return 0
    fzx::plural "$n" item
    ((size == 0)) || printf ', %s' "$(numfmt --to=iec "$size" 2> /dev/null || printf '%s bytes' "$size")"
  }
}

# every volume's, whatever the directory
trash::summary_global() { :; }
