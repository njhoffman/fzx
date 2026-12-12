#!/usr/bin/env bash
# sandbox defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/sandbox/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module
declare -gA FZX_COLORS

# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON=$'\U000f0668'
# the icon's color in the menu
FZX_COLORS[sandbox_icon]="38;5;151"
# an option that is set; one fzf changes while running; an event; what the sandbox sent
FZX_COLORS[sandbox_set]="38;5;114"
FZX_COLORS[sandbox_live]="38;5;180"
FZX_COLORS[sandbox_event]="38;5;110"
FZX_COLORS[sandbox_sent]="38;5;223"

# the target's pane beside this one: its width (cells or N%), a split or, with FZX_SIDE_PANE=float, a float
FZX_SANDBOX_WIDTH="${FZX_SANDBOX_WIDTH:-50%}"
# how often the events list looks for new lines while it is open (seconds)
FZX_SANDBOX_INTERVAL="${FZX_SANDBOX_INTERVAL:-1}"

# the options and events change with each step
FZX_PERSIST=none

# the man page's text for an option reads wide: below on narrow terminals
FZX_PREVIEW_LAYOUTS=("0:down,45%,border-top" "130:right,50%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=development

# the item a row is (its id), kept under the cursor across reloads
FZX_ID_NTH=1

# fzx rows (a shell completion list, lib/rows.sh): options and their values, no word a shell takes
FZX_WORD_NTH=none
