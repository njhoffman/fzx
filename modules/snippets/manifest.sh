#!/usr/bin/env bash
# snippets menu entry

snippets::manifest() {
  fzx::entry snippets "Snippets you saved"
}

# snippets::summary: how many snippets
snippets::summary() {
  local dir n
  fzx::require snippets
  fzx::snippets_dir dir
  n="$(command ls -1 -- "$dir/saved" 2> /dev/null | wc -l)"
  printf '%s\n' "$(fzx::plural "$n" snippet)"
}

# the summaries are cached once for every directory: they describe the machine, not the directory
snippets::summary_global() { :; }
