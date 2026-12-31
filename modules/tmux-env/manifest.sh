#!/usr/bin/env bash
# tmux-env menu entries; the summaries count the running server's

tmux-env::manifest() {
  fzx::entry tmux-env 'Tmux key bindings'
  fzx::entry tmux-env:options 'Tmux options, styles, formats and hooks'
  fzx::entry tmux-env:variables 'Tmux format variables and values'
  fzx::entry tmux-env:commands 'Tmux command signatures'
}

tmux-env::applicable() { command -v tmux > /dev/null && command -v python3 > /dev/null; }

tmux-env::summary() {
  command tmux list-sessions > /dev/null 2>&1 || { printf 'no server running\n'; return 0; }
  case "$1" in
    tmux-env) command tmux list-keys | tmux-env::summary_keys ;;
    tmux-env:*)
      # the mode's own list, as its rows count them
      local mode="${1#*:}"
      # shellcheck source=./source.sh
      source "$(dirname "${BASH_SOURCE[0]}")/source.sh" || :
      printf '%s\n' "$(fzx::plural "$(FZX_MODE="$mode" FZX_TOGGLES="" tmux-env::source 2> /dev/null | fzx::count_rows)" "${mode%s}")"
      ;;
  esac
}

# tmux-env::summary_keys: `tmux list-keys` lines -> "N bindings in M tables" ("1 binding" for one)
tmux-env::summary_keys() {
  awk "$FZX_AWK_PLURAL"'{ for (i = 1; i < NF; i++) if ($i == "-T") { n++; if (!seen[$(i + 1)]++) t++; break } }
    END { print plural(n, "binding") " in " plural(t, "table") }'
}

# the summaries are cached once for every directory: they describe the machine, not the directory
tmux-env::summary_global() { :; }
