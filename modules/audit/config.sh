#!/usr/bin/env bash
# audit defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/audit/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module
declare -gA FZX_COLORS FZX_ICON_MODES

# prompt icon (Nerd Font: nf-md-clipboard_check); FZX_ICON="" keeps fzf's own prompt
FZX_ICON=$'\U000f014e'
# the menu's icons for the modes: alert, source_repository, script_text, application, engine, cog_off,
# history, check_all
FZX_ICON_MODES[findings]=$'\U000f0026'
FZX_ICON_MODES[repos]=$'\U000f0cd0'
FZX_ICON_MODES[scripts]=$'\U000f0bc2'
FZX_ICON_MODES[bins]=$'\U000f08c6'
FZX_ICON_MODES[runtimes]=$'\U000f01fa'
FZX_ICON_MODES[configs]=$'\U000f13ce'
FZX_ICON_MODES[runs]=$'\U000f02da'
FZX_ICON_MODES[fixes]=$'\U000f012d'

# the icons' colors in the menu
FZX_COLORS[audit_icon]="38;5;80"
FZX_COLORS[audit_icon_findings]="38;5;179"
FZX_COLORS[audit_icon_repos]="38;5;111"
FZX_COLORS[audit_icon_scripts]="38;5;108"
FZX_COLORS[audit_icon_bins]="38;5;137"
FZX_COLORS[audit_icon_runtimes]="38;5;173"
FZX_COLORS[audit_icon_configs]="38;5;167"
FZX_COLORS[audit_icon_runs]="38;5;141"
FZX_COLORS[audit_icon_fixes]="38;5;114"

# the command in front of a finding
FZX_COLORS[audit_command]='38;5;110'

# the scans whose findings are listed, in this order, and the least severe one shown (critical, error,
# warning, notice, info)
FZX_AUDIT_COMMANDS=(system environment packages repos files backups containers configs scripts ai history)
FZX_AUDIT_SEVERITY="${FZX_AUDIT_SEVERITY:-info}"
# how many saved runs and fixes are listed (0: all)
FZX_AUDIT_RUNS="${FZX_AUDIT_RUNS:-200}"
FZX_AUDIT_FIXES="${FZX_AUDIT_FIXES:-500}"

# rows are long (a message, a path): below until 190 columns
FZX_PREVIEW_LAYOUTS=("0:down,45%,border-top" "190:right,45%")
FZX_POPUP_LAYOUTS=("0:center,100%" "140:center,95%,90%" "220:center,90%,85%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=system

# the item a row is (its id), kept under the cursor across reloads
FZX_ID_NTH=1
