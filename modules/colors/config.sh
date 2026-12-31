#!/usr/bin/env bash
# colors defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/colors/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module

# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON="󰏘"

# the icon's color in the menu
declare -gA FZX_COLORS
FZX_COLORS[colors_icon]="38;5;213"

# fzx mode reads the current config: no cache
FZX_PERSIST=none

# your own colors (the custom mode; also listed in names and offered in pick): "#rrggbb<TAB>name" per line
FZX_COLORS_CUSTOM_FILE="${FZX_COLORS_CUSTOM_FILE:-${FZX_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/fzx}/colors.tsv}"

# term mode: ask the terminal for its colors as the list opens (0: only what its config file says)
FZX_COLORS_TERM_ASK="${FZX_COLORS_TERM_ASK:-1}"
# term mode: the terminal and its config file as NAME:FILE (alacritty or kitty); empty: the terminal on screen and
# the file it runs with
FZX_COLORS_TERM_CONFIG="${FZX_COLORS_TERM_CONFIG:-}"

# X11 color names (lines "R G B name")
FZX_COLORS_RGB_TXT="${FZX_COLORS_RGB_TXT:-/usr/share/X11/rgb.txt}"

# names and codes are short and the swatch fills any width: the preview moves right from 100 columns
FZX_PREVIEW_LAYOUTS=("0:down,45%,border-top" "100:right,50%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=terminal

# the item a row is (its id), kept under the cursor across reloads
FZX_ID_NTH=1
