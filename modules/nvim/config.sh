#!/usr/bin/env bash
# nvim defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/nvim/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module
declare -gA FZX_COLORS FZX_ICON_MODES

# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON=$'\U000f03eb'
FZX_ICON_MODES[oldfiles]="󰋚"

# the icon's color in the menu
FZX_COLORS[nvim_icon]="38;5;114"

# seconds to wait for an nvim to answer: one stuck on a prompt never does
FZX_NVIM_TIMEOUT=2

# a buffer's file name, the mark and count of unsaved changes, and an nvim that does not answer
FZX_COLORS[nvim_name]='1;38;5;111'
FZX_COLORS[nvim_unsaved]='38;5;215'
FZX_COLORS[nvim_stuck]='38;5;203'

# buffers change under the list: ask on every load
FZX_PERSIST=none

# as files: the list needs about 50 columns and code about 80
FZX_PREVIEW_LAYOUTS=("0:down,55%,border-top" "150:right,55%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=development

# the item a row is (its id), kept under the cursor across reloads
FZX_ID_NTH=1
