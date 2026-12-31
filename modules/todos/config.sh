#!/usr/bin/env bash
# todos defaults; override in ~/.config/fzx/config.sh or ~/.config/fzx/modules/todos/config.sh

# shellcheck disable=SC2034  # settings here are read by lib/ and the module

# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON=""

# the icon's color in the menu
declare -gA FZX_COLORS
FZX_COLORS[todos_icon]="38;5;114"

# an item being worked on ("- [~]": pasted into a pane, alt-s, or marked by Claude Code): its mark in the first
# column, in place of the open box, and its color
FZX_TODOS_WIP_ICON="${FZX_TODOS_WIP_ICON:-◐}"
FZX_COLORS[todos_wip]="38;5;221"
# one left behind: a Claude Code session claimed it (~/.shell's todo-claims: the submit hook, or Claude marking
# it) and is gone without giving it back. FZX_TODOS_CLAIMS: the command listing the claims ("" for none)
FZX_TODOS_STALE_ICON="${FZX_TODOS_STALE_ICON:-◌}"
FZX_COLORS[todos_stale]="2;38;5;221"
FZX_TODOS_CLAIMS="${FZX_TODOS_CLAIMS-todo-claims}"

# done items (the done toggle): their box (dim green), and the brighter one of those finished since the system
# booted (their "(done YYYY-MM-DD HH:MM)" tag, else when their checkbox line last changed; listed first among the
# done items in the urgency and updated sorts, title not dimmed). FZX_TODOS_SINCE: an epoch to measure from
# in place of the boot. Empty: nf-md-checkbox_marked_outline and nf-md-checkbox_marked with FZX_ICONS=nerd,
# else ☑ for both (the color tells them apart)
FZX_TODOS_DONE_ICON="${FZX_TODOS_DONE_ICON:-}"
FZX_TODOS_FRESH_ICON="${FZX_TODOS_FRESH_ICON:-}"
FZX_COLORS[todos_fresh]="38;5;36"
FZX_COLORS[todos_done]="2;32"

# the category column with the icons toggle (alt-i, on at start): an icon per category in place of its name,
# with FZX_ICONS=nerd (else the names stay). "*" is any category without its own. The names stay in the
# copied lines and the preview; with the toggle on, a query matches the icon, not the name (alt-i: the names)
# Nerd Font Material Design glyphs: bug nf-md-bug, feature nf-md-creation (sparkles), refactor nf-md-recycle,
# docs nf-md-book_open_variant, test nf-md-test_tube, chore nf-md-broom, perf nf-md-speedometer, module
# nf-md-puzzle, any other nf-md-tag_outline
declare -gA FZX_TODOS_CATEGORY_ICONS
FZX_TODOS_CATEGORY_ICONS[bug]="󰃤"
FZX_TODOS_CATEGORY_ICONS[feature]="󰙴"
FZX_TODOS_CATEGORY_ICONS[refactor]="󰑌"
FZX_TODOS_CATEGORY_ICONS[docs]="󱓷"
FZX_TODOS_CATEGORY_ICONS[test]="󰙨"
FZX_TODOS_CATEGORY_ICONS[chore]="󰃢"
FZX_TODOS_CATEGORY_ICONS[perf]="󰓅"
FZX_TODOS_CATEGORY_ICONS[module]="󰐱"
FZX_TODOS_CATEGORY_ICONS[*]="󰓼"

# the category column's colors, icon or name: FZX_COLORS[todos_category_<category>], todos_category for any other
FZX_COLORS[todos_category_bug]="38;5;203"
FZX_COLORS[todos_category_feature]="38;5;114"
FZX_COLORS[todos_category_refactor]="38;5;75"
FZX_COLORS[todos_category_docs]="38;5;223"
FZX_COLORS[todos_category_test]="38;5;177"
FZX_COLORS[todos_category_chore]="38;5;246"
FZX_COLORS[todos_category_perf]="38;5;214"
FZX_COLORS[todos_category_module]="38;5;80"
FZX_COLORS[todos_category]="36"

# the [~] item a running Claude Code session works on now (todo-claims: the one it started, else the first it
# claimed), as against its others, queued behind it (FZX_TODOS_WIP_ICON)
FZX_TODOS_ACTIVE_ICON="${FZX_TODOS_ACTIVE_ICON:-▶}"
FZX_COLORS[todos_active]="1;38;5;214"

# an item ticked but not pushed yet (its repository's upstream, or dotbare's for the files it tracks, has it open
# or not at all; ticked in the file or in a commit not pushed): listed first, with the open items whatever the done
# toggle, as this icon in this color. A push (or fetch) of the upstream makes it done; without an upstream a
# ticked item is done
FZX_TODOS_UNPUSHED_ICON="${FZX_TODOS_UNPUSHED_ICON:-●}"
FZX_COLORS[todos_unpushed]="38;5;78"

# priorities and due dates, in the list and the preview: P1 (high), P2 (normal; P3 is dim), an overdue date, a
# due date; the project column (all), an open item's box; in the preview, the completed and
# incomplete boxes and the words of the state
FZX_COLORS[todos_p1]="1;31"
FZX_COLORS[todos_p2]="38;5;255"
FZX_COLORS[todos_overdue]="1;31"
FZX_COLORS[todos_due]="38;5;255"
FZX_COLORS[todos_project]="34"
FZX_COLORS[todos_open]="2;37"
FZX_COLORS[todos_completed]="1;38;5;84"
FZX_COLORS[todos_incomplete]="1;38;2;200;216;245"
FZX_COLORS[todos_status]="38;2;163;184;214"

# the preview's "added 4 days ago" and "updated 3 hours ago": muted, and told apart by their color
FZX_COLORS[todos_added]="38;5;110"
FZX_COLORS[todos_updated]="38;5;180"

# directories searched for TODO.md files in the all mode besides ghq's repositories, and single files
FZX_TODOS_ROOTS=()
# outside a git repository, the child modes come from a walk this many directories down for TODO.md files (fd's walk, else
# find's; hidden directories and node_modules skipped), and only when the directory itself has a TODO.md, CLAUDE.md or
# VERSION
FZX_TODOS_TREE_DEPTH=4
FZX_TODOS_FILES=()

# the all mode also reads the TODO.md files the dotbare repository tracks (~/.config/tmux/TODO.md ...):
# its git directory ("" leaves them out; default $DOTBARE_DIR, else ~/.cfg) and work tree ($DOTBARE_TREE,
# else ~)
FZX_TODOS_DOTBARE_DIR="${FZX_TODOS_DOTBARE_DIR-${DOTBARE_DIR:-$HOME/.cfg}}"
FZX_TODOS_DOTBARE_TREE="${FZX_TODOS_DOTBARE_TREE:-${DOTBARE_TREE:-$HOME}}"
# and the top-level TODO.md of git repositories directly under ~ (~/.shell); 0 leaves them out
FZX_TODOS_HOME_REPOS="${FZX_TODOS_HOME_REPOS:-1}"

# the files change under you (Claude Code, other editors): read them on every open
FZX_PERSIST=none

# follow the files while the list is open: a change to one (Claude Code ticking an item, a save in an
# editor) reloads the list, keeping the focused item. 0: only ctrl-r and the list's own actions reload it
FZX_TODOS_WATCH="${FZX_TODOS_WATCH:-1}"
# without inotifywait (inotify-tools), the files are checked every this many seconds instead
FZX_TODOS_WATCH_POLL="${FZX_TODOS_WATCH_POLL:-2}"

# the item's card under the list, as todo-fzf has it
FZX_PREVIEW_LAYOUTS=("0:down,40%,border-top~")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=development

# sorts without a column to mark: no header row under FZX_SORTED_SHOW=header or both
FZX_SORTED_COLUMNS=0

# an item is its title and file (fields 4 and 5), kept under the cursor across reloads as lines move
FZX_ID_NTH=4,5,6

# the updated sort: files blamed at a time
FZX_TODOS_BLAME_JOBS="${FZX_TODOS_BLAME_JOBS:-8}"

# 0: the watcher polls even where inotifywait is installed
FZX_TODOS_WATCH_INOTIFY="${FZX_TODOS_WATCH_INOTIFY:-1}"

# launched in tmux with no --to or --paste: enter sends the picks to the window's Claude Code pane; 0 leaves
# todos a plain list there (--print alone is always a one-shot pick)
FZX_OUTPUT_CLAUDE=1

# the list stays open after enter (--loop by default), in a popup too; the loop key (or 0 here) turns it off
FZX_OUTPUT_LOOP=1

# fzx rows (a shell completion list, lib/rows.sh): items are lines of TODO files, no word a shell takes
FZX_WORD_NTH=none
