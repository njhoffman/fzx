#!/usr/bin/env bash
# colors menu entries

colors::manifest() {
  fzx::entry colors "The 256-color palette"
  fzx::entry colors:16 "The terminal's 16 colors"
  fzx::entry colors:term "The terminal's color settings"
  fzx::entry colors:names "X11 color names"
  fzx::entry colors:fzx "fzx's own colors"
  fzx::entry colors:theme "Theme selector: fzf's and fzx's colors"
}

colors::applicable() {
  [[ "$1" != colors:names ]] || [[ -r "${FZX_COLORS_RGB_TXT:-/usr/share/X11/rgb.txt}" ]]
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
    colors:theme)
      # cheap: the fzf keys and what theme.sh saved (counting fzx's colors loads every module's config)
      # shellcheck source=./theme.sh
      source "$(dirname "${BASH_SOURCE[0]}")/theme.sh" || :
      printf '%s fzf keys and fzx colors, %s saved\n' "$(printf '%s\n' "$COLORS_FZF_KEYS" | wc -l)" \
        "$(colors::theme_saved | wc -l)"
      ;;
    colors:names | colors:fzx)
      # shellcheck source=./source.sh
      source "$(dirname "${BASH_SOURCE[0]}")/source.sh" || :
      printf '%s\n' "$(fzx::plural "$(FZX_MODE="${1#colors:}" colors::source 2> /dev/null | wc -l)" \
        "$([[ "$1" == colors:names ]] && echo name || echo color)")"
      ;;
  esac
}

# the summaries are cached once for every directory: they describe the machine, not the directory
colors::summary_global() { :; }
