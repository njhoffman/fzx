#!/usr/bin/env bash
# stdin preview: the whole line, wrapped (a long one is cut in the list)

stdin::preview() {
  printf '%s\n' "${1-}"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  # shellcheck source=../../lib/core.sh
  declare -F fzx::require > /dev/null || source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  stdin::preview "$@"
}
