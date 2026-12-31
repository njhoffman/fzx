#!/usr/bin/env bash
# files defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/files/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module
declare -gA FZX_KEYS FZX_COLORS

# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON="󰈢"

# the menu's icons for modes that open different lists
declare -gA FZX_ICON_MODES
FZX_ICON_MODES[dirs]="󰉋"
FZX_ICON_MODES[grep]="󰍉"
FZX_ICON_MODES[locate]="󰡦"
# the icon's color in the menu
FZX_COLORS[files_icon]="38;5;75"
FZX_COLORS[files_icon_dirs]="38;5;116"
FZX_COLORS[files_icon_grep]="38;5;170"
FZX_COLORS[files_icon_locate]="38;5;180"

FZX_KEYS[files.into]=ctrl-o  # browse the directory under the cursor (a file's own directory)
FZX_KEYS[files.up]=alt-up    # browse the parent directory
FZX_KEYS[files.filter]=ctrl-t # grep: filter the matches with fzf instead of grepping, and back
FZX_KEYS[files.replace]=alt-s # grep: replace the term's matches (a screen where the query is the replacement)
FZX_KEYS[files.move]=alt-M   # move the selected files or directories (a screen to pick where to)
FZX_KEYS[files.copy]=alt-C   # copy them
FZX_KEYS[files.flags]=alt-a   # files, dirs, grep: fd's or rg's flags (a screen where the query is the flags)

# file lists can be large and change rarely within a few minutes: reuse them across runs
FZX_PERSIST=cache:5m

# never listed or searched, whatever the toggles: tool caches that ignore their own contents (their own
# .gitignore holds "*") but would still show up as directories
FZX_FILES_EXCLUDES=(.git .ruff_cache .mypy_cache .pytest_cache __pycache__ .hypothesis .tox)

# image previews through chafa: symbols works everywhere (tmux popups included); sixels or kitty draw real
# pixels where the terminal (and tmux's allow-passthrough) supports them
FZX_FILES_IMAGE_FORMAT=symbols

# the second preview (the path's git log): how many commits at most
FZX_FILES_HISTORY_MAX="${FZX_FILES_HISTORY_MAX:-50}"

# locate mode: the most paths it lists, and the database whose age the header shows (empty: plocate's, else
# mlocate's)
FZX_FILES_LOCATE_LIMIT="${FZX_FILES_LOCATE_LIMIT:-2000}"
FZX_FILES_LOCATE_DB="${FZX_FILES_LOCATE_DB:-}"

# replace: how many replacements keep their backups (under $FZX_STATE_DIR/files/replace; undo puts the
# newest back)
FZX_FILES_REPLACE_KEEP="${FZX_FILES_REPLACE_KEEP:-20}"

# the list needs about 50 columns and code about 80: the preview moves to the right from 130 columns
FZX_PREVIEW_LAYOUTS=("0:down,40%,border-top" "130:right,55%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=files

# sorts without a column to mark: no header row under FZX_SORTED_SHOW=header or both
FZX_SORTED_COLUMNS=0

# --freeze-left (config/defaults.sh): the icon (or a grep row's path and line) stays; --keep-right keeps the name at the end of the path
FZX_FREEZE_COL=word

# the item a row is (its id), kept under the cursor across reloads
FZX_ID_NTH=1
declare -gA FZX_ID_NTHS
FZX_ID_NTHS[grep]=1,2
FZX_ID_NTHS[replace]=1,2

# replace mode's preview: lines shown on each side of a match
FZX_FILES_REPLACE_CONTEXT="${FZX_FILES_REPLACE_CONTEXT:-3}"
