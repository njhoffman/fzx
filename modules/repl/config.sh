#!/usr/bin/env bash
# repl defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/repl/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module
declare -gA FZX_KEYS FZX_COLORS FZX_REPL_QUERY

# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON="󰘦"
FZX_COLORS[repl_icon]="38;5;151"

# the query each mode starts with
FZX_REPL_QUERY=([jq]=. [yq]=. [awk]='{ print }' [sed]='' [grep]='' [sh]='cat')

# sh: run the pipeline over the input (it never runs as you type: a half-typed command could do anything)
FZX_KEYS[repl.run]=alt-r
# jq and yq: the focused path into the query
FZX_KEYS[repl.path]=tab

# the output is the point: a large preview, below
FZX_PREVIEW_LAYOUTS=("0:down,75%,border-top")

# what the filters read is the input as it was: not kept between opens
FZX_PERSIST=none

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=development
