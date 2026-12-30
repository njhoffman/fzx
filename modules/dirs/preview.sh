#!/usr/bin/env bash
# dirs preview: the recent module's (git branch and change count for a work tree, then the files preview)
# shellcheck source=../recent/preview.sh
source "$(dirname "${BASH_SOURCE[0]}")/../recent/preview.sh"

dirs::preview() { recent::preview "$@"; }

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  # shellcheck source=../../lib/core.sh
  declare -F fzx::require > /dev/null || source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" dirs
  dirs::preview "$@"
}
