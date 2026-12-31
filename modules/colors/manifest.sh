#!/usr/bin/env bash
# colors menu entries

colors::manifest() {
  fzx::entry colors "The 256-color palette and your own colors"
  fzx::entry colors:16 "The terminal's 16 colors"
  fzx::entry colors:term "The terminal's color settings"
  fzx::entry colors:fzx "fzx's own colors"
  fzx::entry colors:fzf "Theme selector: fzf's and fzx's colors"
  fzx::entry colors:claude "Claude Code's theme colors"
}

colors::applicable() {
  # claude mode: for whoever has Claude Code
  [[ "$1" != colors:claude ]] || [[ -d "${CLAUDE_CONFIG_DIR:-$HOME/.claude}" ]]
}

# colors::summary <target>: how many the mode lists, fzx's by the config layers
colors::summary() {
  case "$1" in
    colors) printf '256 colors\n' ;;
    colors:16) printf '16 colors, 8 and bright\n' ;;
    colors:term)
      # shellcheck source=./term.sh
      source "$(dirname "${BASH_SOURCE[0]}")/term.sh" || :
      local kind pid file
      colors::term_find kind pid file
      printf '%s set%s\n' "$(fzx::plural "$(colors::term_config "$kind" "$file" | wc -l)" color)" "${pid:+ in $kind}"
      ;;
    colors:fzf)
      # cheap: the fzf keys and what theme.sh saved (counting fzx's colors loads every module's config)
      # shellcheck source=./theme.sh
      source "$(dirname "${BASH_SOURCE[0]}")/theme.sh" || :
      printf '%s fzf keys and fzx colors, %s saved\n' "$(printf '%s\n' "$COLORS_FZF_KEYS" | wc -l)" \
        "$(colors::theme_saved | wc -l)"
      ;;
    colors:fzx)
      # shellcheck source=./source.sh
      source "$(dirname "${BASH_SOURCE[0]}")/source.sh" || :
      printf '%s\n' "$(fzx::plural "$(FZX_MODE=fzx colors::source 2> /dev/null | wc -l)" color)"
      ;;
    colors:claude)
      COLORS_DIR="$(dirname "${BASH_SOURCE[0]}")"
      # shellcheck source=./claude.sh
      source "$COLORS_DIR/claude.sh" || :
      local theme _
      colors::claude_theme theme _
      printf 'theme %s\n' "${theme#custom:}"
      ;;
  esac
}

# the summaries are cached once for every directory: they describe the machine, not the directory
colors::summary_global() { :; }
