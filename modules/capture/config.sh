#!/usr/bin/env bash
# capture defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/capture/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module
declare -gA FZX_KEYS FZX_COLORS

# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON=""

# the icon's color in the menu
FZX_COLORS[capture_icon]="38;5;117"

# capture another pane of the same window: the next and previous one (alt-[ is avoided: it is how
# terminal escape sequences start)
FZX_KEYS[capture.next]="alt-."
FZX_KEYS[capture.prev]="alt-,"

# what is read: one pane, every pane of its window, or every pane of its session
FZX_KEYS[capture.scope]="alt-s"

# how many lines of scrollback above the screen to read; "" reads all of it (the pane's history-limit)
FZX_CAPTURE_LINES="${FZX_CAPTURE_LINES-}"

# the commands mode: what comes before a command on its line, as an extended regex (tmux does not say where a
# prompt ends). A right-hand prompt, three blanks or more after the command, is left out
FZX_CAPTURE_PROMPT="${FZX_CAPTURE_PROMPT:-"^(.*─)?(❯|λ) +|^[^ ]+@[^ ]+[^\$#%]*[\$#%] +|^(bash|sh|zsh)-[0-9.]+[\$#%] +|^[\$%] +"}"

# kinds of your own: a mode each, listing what its extended regex matches. In your config.sh:
#   FZX_CAPTURE_PATTERNS[tickets]='[A-Z]+-[0-9]+'
declare -gA FZX_CAPTURE_PATTERNS

# the pane changes all the time: capture it on every open and reload
FZX_PERSIST=none

# the position column: the visible screen, and lines above or below it
FZX_COLORS[capture_visible]="38;5;81"
FZX_COLORS[capture_offscreen]="38;5;244"

# the pattern's name in the fingers mode
FZX_COLORS[capture_pattern]="38;5;176"

# the fingers mode: the tmux-fingers to ask (empty: the one this tmux runs), and the height of its split
FZX_CAPTURE_FINGERS_CMD="${FZX_CAPTURE_FINGERS_CMD:-}"
FZX_CAPTURE_SPLIT_SIZE="${FZX_CAPTURE_SPLIT_SIZE:-40%}"

# the context of a hit under the list; to the right on wide terminals
FZX_PREVIEW_LAYOUTS=("0:down,40%,border-top" "150:right,50%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=terminal

# fzx rows (a shell completion list, lib/rows.sh): pane text by line, no word a shell takes
FZX_WORD_NTH=none
