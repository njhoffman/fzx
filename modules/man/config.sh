#!/usr/bin/env bash
# man defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/man/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module
declare -gA FZX_KEYS FZX_COLORS

# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON="󰈙"

# the icon's color in the menu
FZX_COLORS[man_icon]="38;5;109"

# the man database and tldr pages change rarely: lists are cached for a day (ctrl-r reads them again)
FZX_PERSIST=cache:1d

# sections listed in commands mode: a page is listed when its section starts with one of these
# (1 also takes 1p, 1ssl and the like)
FZX_MAN_SECTIONS=(1 8)

# tldr platforms listed after common, and tealdeer's pages directory ("" asks tealdeer)
FZX_MAN_TLDR_PLATFORMS=(linux)
FZX_MAN_TLDR_PAGES="${FZX_MAN_TLDR_PAGES-}"

# the preview goes round the man page, the tldr page and the cheat sheet (cht.sh)
FZX_KEYS[man.view]=alt-v

# where cheat sheets come from (the page's name is sent there; "" leaves them out) and how long one is kept
FZX_MAN_CHEAT_URL="${FZX_MAN_CHEAT_URL-https://cht.sh}"
FZX_MAN_CHEAT_TTL="${FZX_MAN_CHEAT_TTL:-1d}"

# content mode: the shortest query searched for (every page is read)
FZX_MAN_CONTENT_MIN="${FZX_MAN_CONTENT_MIN:-3}"

FZX_COLORS[man_name]='1;38;5;117'
FZX_COLORS[man_section]='38;5;244'

# the page in the preview, from man's own markup (its bold and underline): the text, a bold word (a command, a
# literal), a bold option (-x, --long), an underlined argument, a section heading and the rule under it ("" none),
# a subsection, the header and footer lines, a reference (name(N)), the first match in content mode
FZX_COLORS[man_body]='38;2;111;134;159'
FZX_COLORS[man_bold]='38;2;170;204;255'
FZX_COLORS[man_option]='38;2;81;227;237'
FZX_COLORS[man_arg]='3;38;2;143;166;191'
FZX_COLORS[man_heading]='1;38;2;11;155;255'
FZX_COLORS[man_rule]='38;2;13;59;84'
FZX_COLORS[man_sub]='38;2;23;169;179'
FZX_COLORS[man_header]='38;2;64;95;136'
FZX_COLORS[man_ref]='38;2;23;169;179'
FZX_COLORS[man_match]='48;2;24;31;50'

# a page renders at the preview's width and reads best near 80 columns: right from 160 (88 columns)
FZX_PREVIEW_LAYOUTS=("0:down,50%,border-top" "160:right,55%")
# wide content: a larger popup than the default
FZX_POPUP_LAYOUTS=("0:center,100%" "140:center,95%,90%" "220:center,90%,85%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=shell

# the item a row is (its id), kept under the cursor across reloads
FZX_ID_NTH=1
