#!/usr/bin/env bash
# trash defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/trash/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module
declare -gA FZX_COLORS

# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON="󰩺"
# the icon's color in the menu
FZX_COLORS[trash_icon]="@steel"

FZX_COLORS[trash_size]="@steel"
FZX_COLORS[trash_dim]="@dim"

FZX_PREVIEW_LAYOUTS=("0:down,50%,border-top" "160:right,50%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=files

# the item a row is (its id), kept under the cursor across reloads
FZX_ID_NTH=1
# read on every load: other programs put things there
FZX_PERSIST=none
