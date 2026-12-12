#!/usr/bin/env bash
# stdin preview: the whole line, wrapped (a long one is cut in the list)

stdin::preview() {
  printf '%s\n' "${1-}"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && stdin::preview "$@"
