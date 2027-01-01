#!/usr/bin/env bash
# recent preview: a file or directory as the files module shows it; a directory that is a git work tree
# gets its branch and change count first
# shellcheck source=../files/preview.sh
source "$(dirname "${BASH_SOURCE[0]}")/../files/preview.sh"

# recent::preview <path>
recent::preview() {
  local branch status n=0
  if [[ -d "${1:-}" ]] && branch="$(command git -C "$1" symbolic-ref --quiet --short HEAD 2> /dev/null)"; then
    # with a limit: this runs on every cursor move, and a huge checkout takes seconds
    if status="$(timeout 2 git --no-optional-locks -C "$1" status --porcelain 2> /dev/null)"; then
      [[ -z "$status" ]] || n="$(wc -l <<< "$status")"
      printf '\e[1mgit\e[0m %s  %s changes\n' "$branch" "$n"
    else
      printf '\e[1mgit\e[0m %s\n' "$branch"
    fi
  fi
  files::preview "$@"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  # shellcheck source=../../lib/core.sh
  declare -F fzx::require > /dev/null || source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" recent
  recent::preview "$@"
}
