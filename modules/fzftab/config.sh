#!/usr/bin/env bash
# fzftab defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/fzftab/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module

# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON="󰠳"

# the icon's color in the menu
declare -gA FZX_COLORS
FZX_COLORS[fzftab_icon]="@teal"

# keys of the module's own binds (the previews and notes name them as set here)
declare -gA FZX_KEYS
FZX_KEYS[fzftab.new]="${FZX_KEYS[fzftab.new]:-alt-N}"
FZX_KEYS[fzftab.edit2]="${FZX_KEYS[fzftab.edit2]:-alt-e}"

# the colors are edited in the session and read from the file each time: no cache
FZX_PERSIST=none

# fzf-tab's group colors (map and cycle rows), which ~/.shell's fzf-tab.zsh reads
FZX_FZFTAB_COLORS_FILE="${FZX_FZFTAB_COLORS_FILE:-${SHELL_ROOT:-$HOME/.shell}/zsh/plugin-configs/fzf-tab-colors.tsv}"
# fzf-tab's zstyle spec (zstyles.tsv), the settings mode's catalog; empty: looked for in $FZF_TAB_HOME, zinit's
# plugin directory (njhoffman---fzf-tab) and ~/ghq/github.com/njhoffman/fzf-tab, in data/ then lib/, the first found
FZX_FZFTAB_SPEC="${FZX_FZFTAB_SPEC:-}"
# command lines whose lists and previews an fzx module draws (the sources mode, read only)
FZX_FZFTAB_SOURCES_FILE="${FZX_FZFTAB_SOURCES_FILE:-${SHELL_ROOT:-$HOME/.shell}/zsh/plugin-configs/fzf-tab-sources.tsv}"
# the group names fzf-tab has met, NAME<TAB>COMMAND<TAB>DATE (fzf-tab's group-log zstyle)
FZX_FZFTAB_GROUP_LOG="${FZX_FZFTAB_GROUP_LOG:-${XDG_STATE_HOME:-$HOME/.local/state}/fzf-tab/groups.tsv}"
# a command printing PATTERN<TAB>WHAT for the group names it treats in a way of its own (--groups is
# passed); "" for none
FZX_FZFTAB_PREVIEW_CMD="${FZX_FZFTAB_PREVIEW_CMD-fzf-tab-preview}"
# fzf-tab's group-order (zsh globs): the first pattern's groups come first, the second's next, the
# last's last; "*" stands for the rest
FZX_FZFTAB_ORDER="${FZX_FZFTAB_ORDER-*command*|(*option*|*switch*|*flag*)|*|(*file*|*director*|*path*)|*example*}"
# a row's " -- description" in the preview's sample list, as fzf-tab's description-style
FZX_FZFTAB_DESCRIPTION_STYLE="${FZX_FZFTAB_DESCRIPTION_STYLE-#5f87af italic}"

# short rows; the preview's sample list fits a right preview from 100 columns
FZX_PREVIEW_LAYOUTS=("0:down,50%,border-top" "100:right,50%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=shell

# the item a row is (its id), kept under the cursor across reloads
FZX_ID_NTH=1

# fzx rows (a shell completion list, lib/rows.sh): fzf-tab's own sources and seen names, no word a shell takes
FZX_WORD_NTH=none
