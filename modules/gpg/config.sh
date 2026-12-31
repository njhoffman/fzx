#!/usr/bin/env bash
# gpg defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/gpg/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module
declare -gA FZX_COLORS

# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON="󰯄"
declare -gA FZX_ICON_MODES
FZX_ICON_MODES[secret]="󰌆"
# the icon's color in the menu
FZX_COLORS[gpg_icon]="@gold"
FZX_COLORS[gpg_icon_secret]="@brown"

# a key you trust (ultimate or full) and the secret mark; expired, revoked or disabled keys
FZX_COLORS[gpg_trusted]="@ok"
FZX_COLORS[gpg_dim]="@dim"

# the key's listing reads wide: below until 160, then on the right
FZX_PREVIEW_LAYOUTS=("0:down,50%,border-top" "160:right,50%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=system

# the item a row is (its id), kept under the cursor across reloads
FZX_ID_NTH=1
