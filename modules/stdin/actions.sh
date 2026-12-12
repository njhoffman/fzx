#!/usr/bin/env bash
# stdin actions: none of its own; enter prints the selection, and fzx's copy keys work on the lines

stdin::action() {
  printf 'stdin: no action %s\n' "${1:-}" >&2
  return 2
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && stdin::action "$@"
