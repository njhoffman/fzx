#!/usr/bin/env bash
# torrents defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/torrents/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module
declare -gA FZX_COLORS FZX_KEYS

# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON=$'\U000f01da'

# the icon's color in the menu
FZX_COLORS[torrents_icon]="38;5;114"

FZX_KEYS[torrents.files]=ctrl-o # browse the download in the files module

# Transmission's web API: its remote access (the app's preferences, or transmission-daemon)
FZX_TORRENTS_URL="${FZX_TORRENTS_URL:-http://127.0.0.1:9091/transmission/rpc}"
# NAME:PASSWORD, when remote access asks for one
FZX_TORRENTS_AUTH="${FZX_TORRENTS_AUTH:-}"
# seconds to wait for an answer
FZX_TORRENTS_TIMEOUT=5

# a torrent's state
FZX_COLORS[torrents_down]='38;5;111'
FZX_COLORS[torrents_up]='38;5;114'
FZX_COLORS[torrents_stopped]='38;5;244'
FZX_COLORS[torrents_error]='38;5;203'

# they move under the list: ask on every load
FZX_PERSIST=none

# the rows' columns and the name need about 100 columns
FZX_PREVIEW_LAYOUTS=("0:down,50%,border-top" "170:right,45%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=other

# the item a row is (its hash), kept under the cursor across reloads
FZX_ID_NTH=1
