#!/usr/bin/env bash
# snippets defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/snippets/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module
declare -gA FZX_COLORS

# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON="󰅌"
# the icon's color in the menu
FZX_COLORS[snippets_icon]="@gold"

# snippet names
FZX_COLORS[snippets_name]="@name"

# the files change under the list (edits, the clipboard module's save): read them on every load
FZX_PERSIST=none

# the text is what is read: below until 150, then on the right
FZX_PREVIEW_LAYOUTS=("0:down,50%,border-top" "150:right,50%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=shell

# the item a row is (its id), kept under the cursor across reloads
FZX_ID_NTH=1
