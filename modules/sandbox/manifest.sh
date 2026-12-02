#!/usr/bin/env bash
# sandbox menu entry: inside tmux, where fzf and curl are

sandbox::manifest() {
  fzx::entry sandbox "fzf sandbox: options on a live fzf"
}

sandbox::applicable() {
  [[ -n "${TMUX:-}" ]] && command -v fzf > /dev/null && command -v curl > /dev/null
}

# sandbox::summary <target>: the fzf it tries things on
sandbox::summary() {
  printf 'fzf %s\n' "$(command fzf --version 2> /dev/null | cut -d' ' -f1)"
}

sandbox::summary_global() { :; }
