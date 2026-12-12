#!/usr/bin/env bash
# stdin defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/stdin/config.sh

# shellcheck disable=SC2034  # read by lib/ and the module
# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON="󰞷"

# the piped lines are the session's own: nothing to keep across runs
FZX_PERSIST=none

# the item a row is (its id): the line itself
FZX_ID_NTH=-1

# a popup is sized to the lines (lib/fit.sh)
FZX_POPUP_FIT=1
