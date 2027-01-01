#!/usr/bin/env bash
# clipboard defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/clipboard/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module
declare -gA FZX_COLORS

# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON="󰅍"
declare -gA FZX_ICON_MODES
FZX_ICON_MODES[now]="󰅌"
FZX_ICON_MODES[pastes]="󰋚"
# the icon's color in the menu
FZX_COLORS[clipboard_icon]="@gold"
FZX_COLORS[clipboard_icon_now]="@gold"
FZX_COLORS[clipboard_icon_pastes]="@gold"

# where a copy or a paste came from: each source's color, any other's
FZX_COLORS[clipboard_source]="@text"
FZX_COLORS[clipboard_source_nvim]="@blue"
FZX_COLORS[clipboard_source_zsh]="@green"
FZX_COLORS[clipboard_source_tmux]="@teal"
FZX_COLORS[clipboard_source_claude]="@orange"
FZX_COLORS[clipboard_source_gui]="@gold"
FZX_COLORS[clipboard_dim]="@dim"

# copies are private text: fzx's log gets no arguments, and no list of them is written to disk
FZX_LOG_ARGS=0
FZX_PERSIST=none

# the paste history (lib/snippets.sh): how many pastes it keeps; FZX_SNIPPETS_HISTORY=0 records none (set both in
# ~/.config/fzx/config.sh: the capture and tmux modules record too)
FZX_SNIPPETS_HISTORY_MAX="${FZX_SNIPPETS_HISTORY_MAX:-200}"

# the text is what is read: below until 180, then on the right
FZX_PREVIEW_LAYOUTS=("0:down,50%,border-top" "180:right,45%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=system

# the item a row is (its id), kept under the cursor across reloads
FZX_ID_NTH=1
