#!/usr/bin/env bash
# shell defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/shell/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module
declare -gA FZX_COLORS

# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON=""

# the menu's icons for modes that open different lists
declare -gA FZX_ICON_MODES
FZX_ICON_MODES[aliases]="󰌹"
FZX_ICON_MODES[functions]="󰊕"
FZX_ICON_MODES[params]="󰫧"
FZX_ICON_MODES[completions]="󰌒"
FZX_ICON_MODES[problems]="󰀪"
FZX_ICON_MODES[zstyles]="󰒓"
# the icons' colors in the menu
FZX_COLORS[shell_icon]="@green"
FZX_COLORS[shell_icon_aliases]="@gold"
FZX_COLORS[shell_icon_functions]="@sky"
FZX_COLORS[shell_icon_params]="@blue"
FZX_COLORS[shell_icon_completions]="@green"
FZX_COLORS[shell_icon_problems]="@bad"
FZX_COLORS[shell_icon_zstyles]="@purple"

# the shell changes: read it on every open
FZX_PERSIST=none

# the zsh dump (shell/fzx.zsh writes it at the first prompt; its shell widget before opening the module) is
# used while younger than this many seconds; older or missing, an interactive `zsh -ic` dumps the shell
FZX_SHELL_DUMP_TTL="${FZX_SHELL_DUMP_TTL:-86400}"
# parameters and zstyles whose upper-cased names (a style's - as _) match this extended regular expression have their values masked, as do those with a password in a URL (the
# reveal toggle shows exported ones). The zsh side reads FZX_SHELL_SECRETS from its own environment, with
# the same default: set it there too (zshrc) when you change it
FZX_SHELL_SECRETS="${FZX_SHELL_SECRETS:-TOKEN|SECRET|PASSWORD|PASSWD|PASSPHRASE|CREDENTIAL|API_?KEY|_KEY\$|PASS\$|(^|_)PAT\$}"

FZX_COLORS[shell_name]='1;@sky'
FZX_COLORS[shell_kind]='@gold'
# the type icon before a parameter's name
FZX_COLORS[shell_param_icon]="@steel"
FZX_COLORS[shell_value]='@text'
FZX_COLORS[shell_export]='1;@blue'
FZX_COLORS[shell_masked]='@bad'
FZX_COLORS[shell_context]='@steel'

# where the zstyles mode's edit (ctrl-e) looks for the line that sets a style: files, and directories searched
# whole. zsh does not record where a style was set, so one set in a loop or through a variable is not found
FZX_SHELL_ZSTYLE_PATHS=("${ZDOTDIR:-$HOME}/.zshrc")

# the completions mode lists zsh-complete's bindings (~/.shell's completion manager): the command (empty:
# zsh-complete on PATH, else $SHELL_ROOT or ~/.shell's scripts/zsh-complete). Listing them takes it 15s or
# more, so its list is kept in $FZX_CACHE_DIR/shell/completions.tsv this many seconds; the reload key (ctrl-r) asks again
FZX_SHELL_ZSH_COMPLETE="${FZX_SHELL_ZSH_COMPLETE:-}"
FZX_SHELL_COMPLETIONS_TTL="${FZX_SHELL_COMPLETIONS_TTL:-86400}"
# where zsh-complete keeps the completions it downloads, a directory per source (the other sources in the preview)
FZX_SHELL_COMPLETION_SOURCES="${FZX_SHELL_COMPLETION_SOURCES:-${XDG_DATA_HOME:-$HOME/.local/share}/zsh/completions/sources}"
# where your own completions (its source static) are
FZX_SHELL_COMPLETIONS_OWN="${FZX_SHELL_COMPLETIONS_OWN:-$HOME/.shell/zsh/completions}"
# the preview's average time leaves out completions made at a load per CPU above this, unless there are no others
FZX_SHELL_LOAD_MAX="${FZX_SHELL_LOAD_MAX:-4}"
# the provider column: the curated ones (static, generated, local), the system's, the rest (plugins, fetched
# sources, carapace, bash)
FZX_COLORS[shell_provider_own]='@green'
FZX_COLORS[shell_provider_system]='@dim'
FZX_COLORS[shell_provider]='@gold'

# the problems mode, and the completions' PROB column: what is broken, what is badly formatted, what you flagged
FZX_COLORS[shell_problem_error]='@bad'
FZX_COLORS[shell_problem_format]='@gold'
FZX_COLORS[shell_problem_flagged]='@sky'

# names are short and tldr pages want about 70 columns: the preview moves right from 110
FZX_PREVIEW_LAYOUTS=("0:down,50%,border-top" "110:right,60%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=shell

# the item a row is (its id), kept under the cursor across reloads
FZX_ID_NTH=1,2
