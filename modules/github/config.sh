#!/usr/bin/env bash
# github defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/github/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module
declare -gA FZX_KEYS FZX_COLORS

# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON=""

# the menu's icons for modes that open different lists
declare -gA FZX_ICON_MODES
FZX_ICON_MODES[starred]=""
FZX_ICON_MODES[code]=""
FZX_ICON_MODES[issues]=""
FZX_ICON_MODES[prs]=""
FZX_ICON_MODES[notifications]=""
# the icon's color in the menu
FZX_COLORS[github_icon]="38;5;255"
FZX_COLORS[github_icon_code]="38;5;177"
FZX_COLORS[github_icon_starred]="38;5;220"
FZX_COLORS[github_icon_issues]="38;5;114"
FZX_COLORS[github_icon_prs]="38;5;141"
FZX_COLORS[github_icon_notifications]="38;5;75"

FZX_KEYS[github.into]=ctrl-o   # repos, mine, starred: the repository's hub (files, issues, PRs, runs); code: its files
FZX_KEYS[github.narrow]=alt-p  # code: search only the repository under the cursor; the others: its code
FZX_KEYS[github.filter]=ctrl-t # repos, code: filter the results with fzf instead of searching, and back

# results per search (gh search --limit, at most 100 for code)
FZX_GITHUB_LIMIT="${FZX_GITHUB_LIMIT:-100}"
# a search, your repositories and your stars are served from $FZX_CACHE_DIR/github for this long (90,
# 90s, 5m, 2h, 1d; ctrl-r does not refresh them: star/unstar does, or `fzx gc`); file contents and trees
# are cached by their sha and never expire
FZX_GITHUB_CACHE_TTL="${FZX_GITHUB_CACHE_TTL:-1h}"
# issue, pull request, notification and workflow run lists (and a repository's hub) (they change more often) are kept this long; an action on one
# drops them
FZX_GITHUB_ISSUES_TTL="${FZX_GITHUB_ISSUES_TTL:-2m}"
# the searches left that the search and error previews show are asked again after this long
FZX_GITHUB_LIMITS_TTL="${FZX_GITHUB_LIMITS_TTL:-20s}"
# a pull request's review threads in its preview: how many lines of the diff above each thread's comments
FZX_GITHUB_HUNK_LINES=4
# recent searches per mode, kept in $FZX_STATE_DIR/github/history-<mode>
FZX_GITHUB_HISTORY_MAX="${FZX_GITHUB_HISTORY_MAX:-200}"
# clones (alt-c, `clone`, `repos --clone-missing`) over ssh: mine (your own repositories, which you push
# to), always or never
FZX_GITHUB_CLONE_SSH="${FZX_GITHUB_CLONE_SSH:-mine}"
# where fetch (alt-d) writes; empty: the directory fzx was started in
FZX_GITHUB_FETCH_DIR="${FZX_GITHUB_FETCH_DIR:-}"
# files larger than this (bytes) are not previewed
FZX_GITHUB_PREVIEW_MAX="${FZX_GITHUB_PREVIEW_MAX:-1000000}"

FZX_COLORS[github_owner]="38;5;244"
FZX_COLORS[github_name]="1;38;5;75"
FZX_COLORS[github_star]="38;5;220"
FZX_COLORS[github_count]="38;5;250"
FZX_COLORS[github_match]="1;38;5;195;48;5;23"
# issues and pull requests: open (and approved), closed (and changes requested), merged, draft
FZX_COLORS[github_open]="38;5;114"
FZX_COLORS[github_closed]="38;5;203"
FZX_COLORS[github_merged]="38;5;141"
FZX_COLORS[github_draft]="38;5;244"
# the preview's comment and review header lines: the author (the rule, association and date are dim; a
# verdict takes open, closed or github_running)
FZX_COLORS[github_author]="1;38;5;75"
# workflow runs in progress or queued (succeeded, failed and cancelled ones take open, closed and draft)
FZX_COLORS[github_running]="38;5;180"
# notifications: the unread mark, the subject's type icon
FZX_COLORS[github_unread]="38;5;75"
FZX_COLORS[github_type]="38;5;110"

# searches are cached by the module itself (per query); the session keeps the list across mode switches
FZX_PERSIST=session

# a repository's README and a file's contents need room: the preview to the right from 140 columns
FZX_PREVIEW_LAYOUTS=("0:down,55%,border-top" "140:right,55%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=development

# --freeze-left (config/defaults.sh): repository lists: the icons and the name stay
declare -gA FZX_FREEZE_COLS
FZX_FREEZE_COLS[repos]=43
FZX_FREEZE_COLS[mine]=43
FZX_FREEZE_COLS[starred]=43

# the item a row is (its id), kept under the cursor across reloads
FZX_ID_NTH=1,2,3

# fzx rows (lib/rows.sh): rows whose second field is "error" (a failed listing or search) are not completions
FZX_ROWS_KIND_NTH=2
