#!/usr/bin/env bash
# tmux menu entries; the summaries describe the running server

tmux::manifest() {
  fzx::entry tmux 'Tmux sessions (alt-s switches or attaches)'
  fzx::entry tmux:windows 'Tmux windows across all sessions'
  fzx::entry tmux:panes 'Tmux panes across all sessions'
  fzx::entry tmux:buffers 'Tmux paste buffers'
}

tmux::applicable() { command -v tmux > /dev/null && command -v python3 > /dev/null; }

tmux::summary() {
  command tmux list-sessions > /dev/null 2>&1 || { printf 'no server running\n'; return 0; }
  case "$1" in
    tmux)
      command tmux list-sessions -F '#{session_attached}' |
        awk "$FZX_AWK_PLURAL"'{ n++; if ($1 > 0) a++ } END { printf "%s, %d attached\n", plural(n, "session"), a }'
      ;;
    tmux:windows)
      command tmux list-windows -a -F '#{session_id}' |
        awk "$FZX_AWK_PLURAL"'{ n++; if (!seen[$1]++) s++ } END { print plural(n, "window") " across " plural(s, "session") }'
      ;;
    tmux:panes)
      command tmux list-panes -a -F '#{window_id}' |
        awk "$FZX_AWK_PLURAL"'{ n++; if (!seen[$1]++) w++ } END { print plural(n, "pane") " across " plural(w, "window") }'
      ;;
    tmux:buffers) printf '%s\n' "$(fzx::plural "$(command tmux list-buffers -F x | wc -l)" buffer)" ;;
    *) return 0 ;;
  esac
}

# the summaries are cached once for every directory: they describe the machine, not the directory
tmux::summary_global() { :; }
