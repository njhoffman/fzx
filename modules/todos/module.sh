#!/usr/bin/env bash
# todos: open items of TODO.md files (todo-status's format) with priority, category, due date and the
# item's card in the preview; todo-fzf's picker. `fzx -m todos[:all] [--dir DIR] [--paste PANE] [QUERY...]`.
# Enter prints "TODO.md:LINE ☐  (Pn) [category] Title" per selected item; with --paste PANE (fzx's --to PANE)
# it pastes those lines into that tmux pane instead (bracketed: nothing is submitted). In tmux with neither, the
# window's Claude Code pane is the target (FZX_OUTPUT_CLAUDE=0: off; several Claude panes: the one in this git
# project), --loop given or not. The list stays open after enter by default, in a popup too (FZX_OUTPUT_LOOP=0
# or the loop key: closes); --print alone is a one-shot pick. Submitted to Claude,
# they mark the items as being worked on ("- [~]", the first column's FZX_TODOS_WIP_ICON; ~/.shell's
# claude-todo-submit-hook). The session that marked an item claims it (~/.shell's todo-claims) and gives it back
# at its end unless finished; an item whose session is gone without that is left behind (FZX_TODOS_STALE_ICON ◌,
# its line "◌" too: submitted, the new session takes it over). The done toggle (alt-d) adds the finished
# items, after the open ones; those finished since the system booted (FZX_TODOS_SINCE overrides the time) come
# first among them, in a bright filled box with the title undimmed (FZX_TODOS_FRESH_ICON), the rest in an
# outline box (FZX_TODOS_DONE_ICON); the ones moved to a TODO.done.md beside the file (~/.shell's todo-status
# --rotate) are listed too, and no action edits them. When an item was finished is its "(done YYYY-MM-DD HH:MM)" tag, which the
# done action (ctrl-d) writes, else when its checkbox line last changed (git blame, cached per file). The updated
# sort keeps those three groups (open, finished since boot, done) and orders each by its items' last change
# (git blame over their lines). The icons toggle (alt-i, on at start) draws the category column as Nerd Font
# icons (FZX_TODOS_CATEGORY_ICONS; the names with it off, or with FZX_ICONS other than nerd). Files are read on every
# load: ctrl-r rescans. With no mode named and no TODO.md here or above, it starts in all.

FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"

# shellcheck disable=SC2034  # FZX_ACTION_ARGS*, FZX_OUTPUT_ACTION: read by lib/
todos::opts() {
  local pane="" query=() i
  for ((i = 0; i < ${#FZX_ARGS[@]}; i++)); do
    if [[ "${FZX_ARGS[i]}" == --paste ]]; then
      pane="${FZX_ARGS[i + 1]:-}"
      ((i++))
    elif [[ "${FZX_ARGS[i]}" == --dir ]]; then
      # the project whose Claude Code pane the list sends to, when the window has several (lib/output.sh)
      FZX_OUTPUT_CLAUDE_DIR="${FZX_ARGS[i + 1]:-}"
      ((i++))
    else
      query+=("${FZX_ARGS[i]}")
    fi
  done
  FZX_OPTS+=(
    --delimiter=$'\t'
    --with-nth=2
    --accept-nth=3
    --multi
    --tiebreak=index
    --preview "$(fzx::cb preview '{s1}')"
    "--preview-window=down,40%,nohidden"
  )
  # the rest of the args seed the search ("p1" filters by priority, "bug" by category)
  ((${#query[@]})) && FZX_OPTS+=("--query=${query[*]}")
  # no row named: fzf runs nothing that names one while the list is empty (the focused item is FZF_CURRENT_ITEM)
  FZX_ACTION_ARGS_FOR['add']='{q}'
  FZX_ACTION_ARGS_FOR['copy']='{+4}'
  FZX_ACTION_ARGS_FOR['copy-line']='{+3}'
  # --paste PANE is fzx's --to PANE (lib/output.sh binds enter and ctrl-]), kept for /todo-pop and tmux's
  # alt-i; the paste action row hands the same lines to the pane from the actions menu
  if [[ -n "$pane" ]]; then
    FZX_ACTION_ARGS_FOR['paste']="$(printf '%q' "$pane") {+1} {+3}"
    if [[ "$pane" =~ ^%[0-9]+$ ]]; then
      export FZX_OUTPUT_PANE="$pane"
    else
      fzx::log warn "todos: --paste needs a tmux pane id (%N): $pane"
    fi
  fi
  # what goes out (a paste into a pane: --paste, fzx's --to, or the Claude Code pane fzx finds; or printed with
  # --loop) is the items' lines through the send action, set before lib picks a pane (lib/output.sh); they are
  # marked as being worked on ("- [~]") once submitted to Claude (~/.shell's claude-todo-submit-hook)
  FZX_OUTPUT_ACTION=send
  FZX_ACTION_ARGS_FOR['send']='{+1} {+3}'
  return 0
}

fzx::module_main "$@"
