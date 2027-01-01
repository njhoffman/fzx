#!/usr/bin/env bash
# transcript: a Claude Code session as its conversation, from ~/.shell's claude-log. `fzx -m transcript[:prompts|:all|
# :sessions] [--session ID | --pane PANE | --file PATH]`. The list is the session's entries, newest first: your
# prompts, Claude's replies and recaps (log), with notices, tool calls and turn ends a toggle away (alt-1..3) or all
# of them (all). The preview is the entry in full: a prompt with its turn (length, tool calls, files changed, last
# reply), a reply with the tool calls after it and their output, a tool call's input and result. The list follows
# the transcript as the session writes it: on the newest entry it moves to each new one, elsewhere it stays put.
# Enter reads the entry in the pager; in sessions it opens that session. alt-t goes to the session's tmux pane,
# alt-Y copies the entries' text.

FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"

# shellcheck disable=SC2034  # FZX_ACTION_ARGS_FOR, FZX_ENTER_DESC: read by lib/
transcript::opts() {
  # the ids are numbers: the note names the row
  # shellcheck disable=SC2034  # read by lib/actions.sh
  FZX_NOTE_ITEMS_FOR['copy']='{+3}'
  FZX_OPTS+=(
    --delimiter=$'\t'
    --with-nth=3
    --accept-nth=1
    --tiebreak=index
    --multi
    --preview "$(fzx::cb preview '{s1}' '{2}')"
  )
  # read again as the session goes on: no spinner blinking beside the prompt
  [[ -n "${FZX_SPINNER:-}" ]] || FZX_OPTS+=(--no-spinner)
  local other
  if [[ "${FZX_MODE:-log}" != sessions ]] && ((${#FZX_ARGS[@]} == 0)) && transcript::elsewhere other; then
    FZX_OPTS+=("--header=no session in this project: the newest one, of $other")
  fi
  FZX_ENTER_DESC="read the entry in the pager; sessions: open the session"
  if fzx::in_session; then
    fzx::bind enter "transform:$(fzx::cb transform enter '{1}' '{2}')" "read the entry in the pager; sessions: open the session"
  fi
}

fzx::module_main "$@"
