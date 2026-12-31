#!/usr/bin/env bash
# notifications defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/notifications/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module
declare -gA FZX_COLORS

# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON="󰂚"
declare -gA FZX_ICON_MODES
FZX_ICON_MODES[open]="󰂞"
# the icon's color in the menu
FZX_COLORS[notifications_icon]="@gold"
FZX_COLORS[notifications_icon_open]="@gold"

# the program's name, by urgency, and the rest of the row
FZX_COLORS[notifications_low]="@steel"
FZX_COLORS[notifications_normal]="@blue"
FZX_COLORS[notifications_critical]="@bad"
FZX_COLORS[notifications_dim]="@dim"

# notifications are private text: fzx's log gets no arguments, and no list of them is written to disk
FZX_LOG_ARGS=0
FZX_PERSIST=none

FZX_PREVIEW_LAYOUTS=("0:down,40%,border-top" "160:right,45%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=system

# the item a row is (its id), kept under the cursor across reloads
FZX_ID_NTH=1
