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
FZX_ICON_MODES[go]=$'\ue627'
FZX_ICON_MODES[updates]=$'\U000f06b0'

# the icons' colors in the menu
FZX_COLORS[packages_icon]="@brown"
FZX_COLORS[packages_icon_apt]="@red"
FZX_COLORS[packages_icon_available]="@red"
FZX_COLORS[packages_icon_upgradable]="@gold"
FZX_COLORS[packages_icon_snap]="@orange"
FZX_COLORS[packages_icon_flatpak]="@cyan"
FZX_COLORS[packages_icon_uv]="@purple"
FZX_COLORS[packages_icon_cargo]="@brown"
FZX_COLORS[packages_icon_pnpm]="@gold"
FZX_COLORS[packages_icon_gem]="@red"
FZX_COLORS[packages_icon_go]="@cyan"
FZX_COLORS[packages_icon_updates]="@teal"

# rows and previews
FZX_COLORS[packages_name]='@text'
FZX_COLORS[packages_title]='1;@white'
FZX_COLORS[packages_version]='@steel'
FZX_COLORS[packages_installed]='@ok'
FZX_COLORS[packages_missing]='@faint'
FZX_COLORS[packages_upgrade]='@gold'
# the updates mode's levels: major, minor, patch, and a system manager's newer build (audit's "update")
FZX_COLORS[packages_major]='@bad'
FZX_COLORS[packages_minor]='@gold'
FZX_COLORS[packages_patch]='@teal'
FZX_COLORS[packages_update]='@gold'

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
