#!/usr/bin/env bash
# repl defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/repl/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module
declare -gA FZX_KEYS FZX_COLORS FZX_REPL_QUERY

# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON="󰘦"
FZX_COLORS[repl_icon]="@mist"
# the preview's first line when the filter fails (its error)
FZX_COLORS[repl_error]="@bad"

# the query each mode starts with
FZX_REPL_QUERY=([jq]=. [yq]=. [awk]='{ print }' [sed]='' [grep]='' [sh]='cat')

# sh: run the pipeline over the input (it never runs as you type: a half-typed command could do anything);
# alt-r is fzx's soft reload, alt-enter prints the command line
FZX_KEYS[repl.run]=alt-e
# this mode's past filters (ctrl-p and ctrl-n are fzx's reserved keys)
FZX_KEYS[repl.history_prev]=alt-up
FZX_KEYS[repl.history_next]=alt-down
# jq and yq: the focused path into the query
FZX_KEYS[repl.path]=tab

# a filter that does not end: the seconds it may run as you type, and the pipeline alt-e runs; and the output shown, in KB
FZX_REPL_TIMEOUT="${FZX_REPL_TIMEOUT:-10}"
FZX_REPL_RUN_TIMEOUT="${FZX_REPL_RUN_TIMEOUT:-60}"
FZX_REPL_MAX_KB="${FZX_REPL_MAX_KB:-2048}"

# the output is the point: a large preview, below
FZX_PREVIEW_LAYOUTS=("0:down,75%,border-top")

# what the filters read is the input as it was: not kept between opens
FZX_PERSIST=none

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=development
