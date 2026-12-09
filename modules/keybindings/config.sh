#!/usr/bin/env bash
# keybindings defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/keybindings/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module
declare -gA FZX_COLORS

# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON="󰌌"

# the icon's color in the menu
FZX_COLORS[keybindings_icon]="38;5;146"

# bindings change with the shell's config: read them on every open
FZX_PERSIST=none

# the zsh dump (shell/fzx.zsh refreshes it whenever an fzx widget runs) is used while younger than this
# many seconds; older or missing, an interactive `zsh -ic` dumps them (about a second)
FZX_KEYBINDINGS_ZSH_TTL="${FZX_KEYBINDINGS_ZSH_TTL:-86400}"
# widgets bound to these are not listed
FZX_KEYBINDINGS_ZSH_SKIP=(self-insert self-insert-unmeta undefined-key digit-argument)

FZX_COLORS[keys_map]='38;5;250'
FZX_COLORS[keys_key]='1;38;5;255'
FZX_COLORS[keys_widget]='38;5;117'
FZX_COLORS[keys_user]='38;5;147'

# rows (key, widget, description) want about 70 columns, the preview less: right from 140
FZX_PREVIEW_LAYOUTS=("0:down,40%,border-top" "140:right,45%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=shell

# the item a row is (its id), kept under the cursor across reloads
FZX_ID_NTH=1
