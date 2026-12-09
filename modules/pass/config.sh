#!/usr/bin/env bash
# pass defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/pass/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module
declare -gA FZX_KEYS FZX_COLORS

# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON=$'\U000f07f5'
# the icon's color in the menu
FZX_COLORS[pass_icon]="38;5;179"
# an entry's folder and name; a field's key
FZX_COLORS[pass_folder]="38;5;244"
FZX_COLORS[pass_name]="38;5;223"
FZX_COLORS[pass_key]="38;5;110"

FZX_KEYS[pass.fields]=ctrl-o # an entry's fields (decrypts it once)

# the store (pass's PASSWORD_STORE_DIR) and the command
FZX_PASS_DIR="${FZX_PASS_DIR:-${PASSWORD_STORE_DIR:-$HOME/.password-store}}"
FZX_PASS_CMD="${FZX_PASS_CMD:-pass}"
# generate's length; how long a copied field stays before the clipboard is given back (pass's own
# PASSWORD_STORE_CLIP_TIME for the password, which pass -c clears)
FZX_PASS_LENGTH="${FZX_PASS_LENGTH:-25}"
FZX_PASS_CLIP_TIME="${FZX_PASS_CLIP_TIME:-${PASSWORD_STORE_CLIP_TIME:-45}}"
# type: seconds to wait for the focus to go back before typing
FZX_PASS_TYPE_DELAY="${FZX_PASS_TYPE_DELAY:-0.4}"

# nothing kept: the list is a directory listing, and a field list comes from a decrypted entry
FZX_PERSIST=none

# names, dates and recipients: short lines
FZX_PREVIEW_LAYOUTS=("0:down,40%,border-top" "100:right,45%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=system

# the item a row is (its id), kept under the cursor across reloads
FZX_ID_NTH=1
