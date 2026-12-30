#!/usr/bin/env bash
# packages defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/packages/config.sh
# apt and snap actions run through sudo when fzx is not root (in the foreground, so it can prompt).

# shellcheck disable=SC2034  # settings here are read by lib/ and the module
declare -gA FZX_COLORS FZX_ICON_MODES

# prompt icon (Nerd Font: nf-oct-package); FZX_ICON="" keeps fzf's own prompt
FZX_ICON=$''
FZX_ICON_MODES[apt]=$''
FZX_ICON_MODES[available]=$''
FZX_ICON_MODES[upgradable]=$'\U000f0060'
FZX_ICON_MODES[snap]=$''
FZX_ICON_MODES[flatpak]=$''
FZX_ICON_MODES[uv]=$''
FZX_ICON_MODES[cargo]=$''
FZX_ICON_MODES[pnpm]=$''
FZX_ICON_MODES[gem]=$''
FZX_ICON_MODES[updates]=$'\U000f06b0'

# the icons' colors in the menu
FZX_COLORS[packages_icon]="38;5;137"
FZX_COLORS[packages_icon_apt]="38;5;161"
FZX_COLORS[packages_icon_available]="38;5;161"
FZX_COLORS[packages_icon_upgradable]="38;5;179"
FZX_COLORS[packages_icon_snap]="38;5;208"
FZX_COLORS[packages_icon_flatpak]="38;5;74"
FZX_COLORS[packages_icon_uv]="38;5;134"
FZX_COLORS[packages_icon_cargo]="38;5;173"
FZX_COLORS[packages_icon_pnpm]="38;5;178"
FZX_COLORS[packages_icon_gem]="38;5;160"
FZX_COLORS[packages_icon_updates]="38;5;80"

# rows and previews
FZX_COLORS[packages_name]='38;5;252'
FZX_COLORS[packages_title]='1;38;5;255'
FZX_COLORS[packages_version]='38;5;110'
FZX_COLORS[packages_installed]='38;5;114'
FZX_COLORS[packages_missing]='38;5;240'
FZX_COLORS[packages_upgrade]='38;5;179'
# the updates mode's levels: major, minor, patch, and a system manager's newer build (audit's "update")
FZX_COLORS[packages_major]='38;5;167'
FZX_COLORS[packages_minor]='38;5;179'
FZX_COLORS[packages_patch]='38;5;80'
FZX_COLORS[packages_update]='38;5;136'

# gem homes listed in the gem mode, "scope:glob" (scope user or system); the gems apt installs under
# /usr/lib/ruby and rubygems-integration belong to apt and are left out
FZX_PACKAGES_GEM_DIRS=("user:$HOME/.local/share/gem/ruby/*" "system:/var/lib/gems/*" "system:/usr/local/lib/ruby/gems/*")

# rows are long (name, version, size, summary) and so are the descriptions: below until 190 columns
FZX_PREVIEW_LAYOUTS=("0:down,50%,border-top" "190:right,50%")
FZX_POPUP_LAYOUTS=("0:center,100%" "140:center,95%,90%" "220:center,90%,85%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=system

# the item a row is (its id), kept under the cursor across reloads
FZX_ID_NTH=1

# a registry search (npm, crates.io, PyPI, RubyGems): results from each, and the seconds each may take
FZX_PACKAGES_SEARCH_LIMIT="${FZX_PACKAGES_SEARCH_LIMIT:-20}"
FZX_PACKAGES_NET_TIMEOUT="${FZX_PACKAGES_NET_TIMEOUT:-10}"
# an installed snap's preview (snap info asks the store) is kept per revision under the cache and shown from
# there; once older than this it is asked again in the background, for the next look
FZX_PACKAGES_SNAP_TTL="${FZX_PACKAGES_SNAP_TTL:-1h}"
