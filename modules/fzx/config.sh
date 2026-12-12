#!/usr/bin/env bash
# fzx module defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/fzx/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module
declare -gA FZX_COLORS FZX_ICON_MODES

# prompt icon (Nerd Font, nf-md-history); FZX_ICON="" keeps fzf's own prompt
FZX_ICON="󰋚"
FZX_ICON_MODES[history]="󰋚"
FZX_ICON_MODES[times]="󱎫"
FZX_ICON_MODES[stats]="󰄨"
# the icon's color in the menu
FZX_COLORS[fzx_icon]="38;5;180"

# entries come and go with every session that ends: read them on every load
FZX_PERSIST=none

# short details: a right preview early
FZX_PREVIEW_LAYOUTS=("0:down,50%,border-top" "120:right,45%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=terminal

# the item a row is (its id), kept under the cursor across reloads
FZX_ID_NTH=1
