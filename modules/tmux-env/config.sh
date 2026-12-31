#!/usr/bin/env bash
# shellcheck disable=SC2034
FZX_ICON=""
FZX_PERSIST=none
# shellcheck disable=SC2034
declare -gA FZX_COLORS
# the icon's color in the menu
FZX_COLORS[tmux-env_icon]="@green"
# the rows and previews, as the tmux module's
FZX_COLORS[tmux_name]='@cyan'
FZX_COLORS[tmux_value]='@mist'
FZX_COLORS[tmux_scope]='@text'
FZX_COLORS[tmux_key]='1;@white'
FZX_COLORS[tmux_changed]='1;@mist'
FZX_COLORS[tmux_dim]='@dim'
FZX_COLORS[tmux_title]='@name'
FZX_COLORS[tmux_flag]='@pink'

# the manual's text reads wide: below until 160 columns, then on the right
FZX_PREVIEW_LAYOUTS=("0:down,55%,border-top" "160:right,50%")
FZX_POPUP_LAYOUTS=("0:center,100%" "140:center,95%,90%" "220:center,90%,85%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=terminal

# the item a row is (its id), kept under the cursor across reloads
FZX_ID_NTH=1
# a shell completion inserts a command's, an option's or a variable's name, their id (fzx rows); a key binding's row is its
# whole bind-key line, no word a shell takes
declare -gA FZX_WORD_NTHS
FZX_WORD_NTHS[keys]=none
