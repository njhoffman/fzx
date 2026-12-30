#!/usr/bin/env bash
# quick actions: run (FZX_QUICK_RUN on each selected row, with the row filled in, on the terminal)

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# quick::action <run> <rows...>
quick::action() {
  local action="${1:-}" row cmd rc=0
  shift
  case "$action" in
    run)
      [[ -n "${FZX_QUICK_RUN[${FZX_MODE:-}]:-}" ]] || {
        printf 'quick: %s has no run command (FZX_QUICK_RUN[%s] in config.sh)\n' "${FZX_MODE:-}" "${FZX_MODE:-}" >&2
        fzx::pause 1
        return 1
      }
      for row in "$@"; do
        quick::fill "${FZX_QUICK_RUN[$FZX_MODE]}" "$row" cmd
        quick::exec "$cmd" || rc=$?
      done
      fzx::pause "$rc"
      return "$rc"
      ;;
    *)
      printf 'quick: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" quick
  quick::action "$@"
}
