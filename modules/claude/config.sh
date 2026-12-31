#!/usr/bin/env bash
# claude defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/claude/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module
declare -gA FZX_KEYS FZX_COLORS

# prompt icon (Nerd Font: robot); FZX_ICON="" keeps fzf's own prompt
FZX_ICON="󰚩"

# the icon's color in the menu
FZX_COLORS[claude_icon]="@brown"

FZX_KEYS[claude.git]=ctrl-o  # the git module on the project
FZX_KEYS[claude.files]=alt-d # the files module on the project
FZX_KEYS[claude.todos]=alt-t # the todos module on the project's TODO.md

# the command the claude and resume actions run (resume adds --continue)
FZX_CLAUDE_CMD=claude
# in tmux, the actions go through this `workspace claude` (tmux config 0.40.0+): the Claude already running
# in the project, else a new one in its main-<name> session. It always runs plain claude, so with another
# FZX_CLAUDE_CMD set this to "" (a new tmux window per project, running FZX_CLAUDE_CMD)
FZX_CLAUDE_WORKSPACE="${XDG_CONFIG_HOME:-$HOME/.config}/tmux/scripts/workspace"
# the background scan (claude-projects --tsv, a few seconds): at most once per FZX_CLAUDE_TTL seconds
FZX_CLAUDE_TTL=120
# the active mode: projects with a session in this many days (or uncommitted or unpushed work)
FZX_CLAUDE_ACTIVE_DAYS=7

# the list is built from the scan cache on every open (ages stay current); the scan keeps it current
FZX_PERSIST=none

FZX_COLORS[claude_name]='@name'
FZX_COLORS[claude_mode_git]='@steel'
FZX_COLORS[claude_mode_dotbare]='@purple'
FZX_COLORS[claude_mode_plain]='@gold'
FZX_COLORS[claude_branch]='@cyan'
FZX_COLORS[claude_changed]='@white'
FZX_COLORS[claude_ahead]='@ok'
FZX_COLORS[claude_behind]='@bad'
FZX_COLORS[claude_todo]='@sky'
FZX_COLORS[claude_p1]='@bad'

# rows run to ~100 columns: the preview goes below until the terminal is wide
FZX_PREVIEW_LAYOUTS=("0:down,50%,border-top" "170:right,45%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=development

# the item a row is (its id), kept under the cursor across reloads
FZX_ID_NTH=1
