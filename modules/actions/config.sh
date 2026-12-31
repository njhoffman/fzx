#!/usr/bin/env bash
# actions defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/actions/config.sh

# shellcheck disable=SC2034  # read by lib/ and the module
# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON=""

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=shell

declare -gA FZX_COLORS
# the rows: the module's action names, fzx's own (copy, copy-line, view), the enter row (what enter does
# when it is not a default action), the key, the default (enter) mark
FZX_COLORS[actions_name]='1;@white'
FZX_COLORS[actions_builtin]='@text'
FZX_COLORS[actions_enter]='1;@green'
FZX_COLORS[actions_key]='@gold;@surface'
FZX_COLORS[actions_default]='@ok'
# the icon of how the action runs: in the terminal, in the background, in fzf's place, asking first; the
# reload mark; the preview's labels and the arguments the action runs on
FZX_COLORS[actions_run]='@steel'
FZX_COLORS[actions_silent]='@dim'
FZX_COLORS[actions_become]='@pink'
FZX_COLORS[actions_confirm]='@bad'
FZX_COLORS[actions_reload]='@steel'
FZX_COLORS[actions_label]='@dim'
FZX_COLORS[actions_arg]='@mist'

# the item a row is (its id), kept under the cursor across reloads
FZX_ID_NTH=1

# a plain popup is sized to the rows (lib/fit.sh)
FZX_POPUP_FIT=1
