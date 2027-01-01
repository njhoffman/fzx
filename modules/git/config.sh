#!/usr/bin/env bash
# git defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/git/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module
declare -gA FZX_KEYS FZX_COLORS

# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON=""

# the icon's color in the menu
FZX_COLORS[git_icon]="@brown"

FZX_KEYS[git.into]=ctrl-o   # branches, tags: the log; log, reflog, stash: the commit's files; worktrees: status; remotes: its branches
FZX_KEYS[git.view]=alt-v    # status, commit, diff: the preview shows the diff or the blame
FZX_KEYS[git.new_branch]=alt-N  # branches: a new branch named by the query, at HEAD, switched to (works with no match)
FZX_KEYS[git.missing]=alt-H     # branches: the commits the branch has that HEAD lacks (HEAD..BRANCH), to pick from
FZX_KEYS[git.templates]=alt-t   # status, clean: GitHub's .gitignore templates, to add to the repository's

# how long the .gitignore templates (gh api /gitignore/templates) are kept
FZX_GIT_TEMPLATES_TTL="${FZX_GIT_TEMPLATES_TTL:-7d}"

# the dotbare repository `--dotfiles` opens (a bare git directory and its work tree; dotbare's own variables
# first, as the todos module reads them); the menu lists it wherever the directory exists
FZX_GIT_DOTBARE_DIR="${FZX_GIT_DOTBARE_DIR-${DOTBARE_DIR:-$HOME/.cfg}}"
FZX_GIT_DOTBARE_TREE="${FZX_GIT_DOTBARE_TREE-${DOTBARE_TREE:-$HOME}}"

# gitmoji's :name: notation in subjects (log, reflog, stash, branches, tags) drawn as emoji when emojify is
# installed; 0 leaves the text
FZX_GIT_EMOJI="${FZX_GIT_EMOJI:-1}"
# commits listed in log mode
FZX_GIT_LOG_LIMIT="${FZX_GIT_LOG_LIMIT:-1000}"

# the second preview (a file's history): how many commits at most
FZX_GIT_HISTORY_MAX="${FZX_GIT_HISTORY_MAX:-50}"

# diffs in the preview are piped through this command: "auto" is delta when it is installed (at the
# preview's width), "" none, anything else a command line, e.g. "diff-so-fancy"
FZX_GIT_DIFF_FILTER="${FZX_GIT_DIFF_FILTER-auto}"

# the destructive verbs (drop, fixup, squash, reword, rebase; components.tsv) are bound only when 1, and ask
# first even then; amend of a pushed commit is allowed too. Exported: the components table is a script
export FZX_GIT_DESTRUCTIVE="${FZX_GIT_DESTRUCTIVE:-0}"

# git color settings applied to every git call here (`-c KEY=VALUE`), over the user's: git's defaults
# draw tags, commit hashes and the decoration parentheses in yellow; cool colors instead
FZX_GIT_COLOR_CONFIG=("color.decorate.tag=bold 117" "color.diff.commit=252")

# log rows and diffs both want about 90 columns: the preview moves right from 170
FZX_PREVIEW_LAYOUTS=("0:down,55%,border-top" "170:right,55%")
# wide content: a larger popup than the default
FZX_POPUP_LAYOUTS=("0:center,100%" "140:center,95%,90%" "220:center,90%,85%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=development

# --freeze-left (config/defaults.sh): the status, hash or stash name stays (the other modes: their first column)
declare -gA FZX_FREEZE_COLS
FZX_FREEZE_COLS[status]=word
# the hash, date and author (a search scope of their own), then the refs and subject
FZX_FREEZE_COLS[log]=nbsp
FZX_FREEZE_COLS[stash]=word
FZX_FREEZE_COLS[reflog]=word
FZX_FREEZE_COLS[commit]=word
FZX_FREEZE_COLS[grep]=word
FZX_FREEZE_COLS[clean]=word

# the item a row is (its id), kept under the cursor across reloads
# (the fourth field is there in reflog only, where one commit has several rows)
FZX_ID_NTH=1,4
declare -gA FZX_ID_NTHS
FZX_ID_NTHS[grep]=1,2
