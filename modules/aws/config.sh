#!/usr/bin/env bash
# aws defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/aws/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module
declare -gA FZX_COLORS FZX_ICON_MODES

# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON=""
FZX_ICON_MODES[logs]=""
FZX_ICON_MODES[ecs]=""
FZX_ICON_MODES[eks]="󱃾"
FZX_ICON_MODES[rds]=""
FZX_ICON_MODES[cache]=""
FZX_ICON_MODES[profiles]=""
FZX_ICON_MODES[volumes]=""
FZX_ICON_MODES[vpcs]=""
FZX_ICON_MODES[subnets]=""
FZX_ICON_MODES[sgs]=""
FZX_ICON_MODES[db-subnets]=""
FZX_ICON_MODES[cache-subnets]=""

# the icon's color in the menu
FZX_COLORS[aws_icon]="@orange"
FZX_COLORS[aws_icon_logs]="@steel"
FZX_COLORS[aws_icon_ecs]="@brown"
FZX_COLORS[aws_icon_eks]="@blue"
FZX_COLORS[aws_icon_rds]="@blue"
FZX_COLORS[aws_icon_cache]="@red"
FZX_COLORS[aws_icon_profiles]="@text"
FZX_COLORS[aws_icon_volumes]="@gold"
FZX_COLORS[aws_icon_vpcs]="@purple"
FZX_COLORS[aws_icon_subnets]="@purple"
FZX_COLORS[aws_icon_sgs]="@red"
FZX_COLORS[aws_icon_db-subnets]="@blue"
FZX_COLORS[aws_icon_cache-subnets]="@red"

# seconds for the CLI to connect and to read an answer, and how many times it tries
FZX_AWS_TIMEOUT="${FZX_AWS_TIMEOUT:-10}"
FZX_AWS_ATTEMPTS="${FZX_AWS_ATTEMPTS:-2}"
# aws-vault's profiles in the profiles mode, when it is installed: auto or off
FZX_AWS_VAULT="${FZX_AWS_VAULT:-auto}"
# describe-cluster requests at a time, for the EKS list
FZX_AWS_JOBS="${FZX_AWS_JOBS:-8}"
# the menu's summaries, for this module: an hour between refreshes (the counts change slowly, and each entry
# starts the CLI, 2-5s of it with the request), and long enough for one CLI run. Set plainly, over the
# global defaults; ~/.config/fzx/modules/aws/config.sh can set its own
FZX_SUMMARY_TTL=3600
FZX_SUMMARY_TIMEOUT=15
# seconds a preview's request (log events, ECS services, EKS node groups) is kept in the session; 0: not kept
FZX_AWS_PREVIEW_TTL="${FZX_AWS_PREVIEW_TTL:-60}"
# events of the latest stream in a log group's preview
FZX_AWS_LOG_LINES="${FZX_AWS_LOG_LINES:-40}"
# how far back following a log group starts
FZX_AWS_TAIL_SINCE="${FZX_AWS_TAIL_SINCE:-1h}"

# lists come over the network: the session keeps them across mode switches (ctrl-r reads them again)
FZX_PERSIST=session

FZX_COLORS[aws_name]='@name'
FZX_COLORS[aws_running]='@ok'
FZX_COLORS[aws_pending]='@text'
FZX_COLORS[aws_stopped]='@bad'

# an instance's details are short, but log events are long: below until 160 columns
FZX_PREVIEW_LAYOUTS=("0:down,55%,border-top" "160:right,50%")
# wide content: a larger popup than the default
FZX_POPUP_LAYOUTS=("0:center,100%" "140:center,95%,90%" "220:center,90%,85%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=system

# the item a row is (its id), kept under the cursor across reloads
FZX_ID_NTH=1
