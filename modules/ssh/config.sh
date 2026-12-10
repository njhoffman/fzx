#!/usr/bin/env bash
# ssh defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/ssh/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module
declare -gA FZX_KEYS FZX_COLORS

# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON="󰣀"
# the icon's color in the menu
FZX_COLORS[ssh_icon]="38;5;110"

# host names, rows never used and labels, a key known_hosts has
FZX_COLORS[ssh_host]="38;5;117"
FZX_COLORS[ssh_dim]="38;5;244"
FZX_COLORS[ssh_known]="38;5;114"

# where the hosts come from: ssh's config (its Include files too), known_hosts, zsh-histdb's database
FZX_SSH_CONFIG="${FZX_SSH_CONFIG:-$HOME/.ssh/config}"
FZX_SSH_KNOWN_HOSTS="${FZX_SSH_KNOWN_HOSTS:-$HOME/.ssh/known_hosts}"
FZX_SSH_HISTDB="${FZX_SSH_HISTDB:-${HISTDB_FILE:-$HOME/.histdb/zsh-history.db}}"
# how many of the commands that named the host the preview lists
FZX_SSH_PREVIEW_COMMANDS="${FZX_SSH_PREVIEW_COMMANDS:-8}"

# short details, rows read whole: below until 150, then on the right
FZX_PREVIEW_LAYOUTS=("0:down,45%,border-top" "150:right,45%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=system

# send and fetch copy with rsync (-a, with its progress) when this is installed, else scp -r; empty: scp
FZX_SSH_RSYNC="${FZX_SSH_RSYNC-rsync}"

FZX_KEYS[ssh.files]=ctrl-o # the files on the host under the cursor (ssh:files)

# ssh:files: how long to wait for the host, the most files listed, whether the preview reads the file there, and
# how many bytes of it
FZX_SSH_TIMEOUT="${FZX_SSH_TIMEOUT:-8}"
FZX_SSH_FILES_LIMIT="${FZX_SSH_FILES_LIMIT:-50000}"
FZX_SSH_PREVIEW_REMOTE="${FZX_SSH_PREVIEW_REMOTE:-1}"
FZX_SSH_PREVIEW_BYTES="${FZX_SSH_PREVIEW_BYTES:-262144}"
# one connection for the listing and the previews, closed this many seconds after the last; empty: one each
FZX_SSH_CONTROL_PERSIST="${FZX_SSH_CONTROL_PERSIST-60}"

# the item a row is (its id), kept under the cursor across reloads
FZX_ID_NTH=1
declare -gA FZX_ID_NTHS
FZX_ID_NTHS[files]=1,2
