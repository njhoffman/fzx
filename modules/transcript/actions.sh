#!/usr/bin/env bash
# transcript actions on the selected ids (an entry's place in the transcript; in sessions a session's id)
#   view:  the entries in full (claude-log --show) in $PAGER; in sessions the session's conversation
#   pane:  the tmux pane the session's Claude runs in (its sessions file names it), while it runs
#   text:  the entries' full text to the clipboard
# transcript::transform enter|watch: enter reads the entry or opens a session; watch is the reload watcher.

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# transcript::_entry_path <var>: the transcript this list shows (state/transcript_path)
transcript::_entry_path() {
  fzx::require session
  fzx::state_get transcript_path "$1" 2> /dev/null && [[ -n "${!1}" ]]
}

# transcript::_session_id <var>: the session this list is about: in sessions the first selected id, else the
# transcript's file name
transcript::_session_id() {
  local _si_path=""
  if [[ "${FZX_MODE:-log}" == sessions ]]; then
    printf -v "$1" '%s' "${2:-}"
  else
    transcript::_entry_path _si_path || return 1
    _si_path="${_si_path##*/}"
    printf -v "$1" '%s' "${_si_path%.jsonl}"
  fi
}

transcript::action() {
  local action="${1:-}" cmd path id sid pane colors=() c=""
  shift
  [[ "${1:-}" == -- ]] && shift
  cmd="$(transcript::cmd)" || { printf 'transcript: claude-log is not installed (FZX_TRANSCRIPT_CMD)\n' >&2; return 2; }
  case "$action" in
    # ctrl-y: what an entry says, not its place in the transcript; a session's id
    copy)
      if [[ "${FZX_MODE:-log}" == sessions ]]; then
        fzx::require builtin
        printf '%s\n' "$@" | fzx::clip && printf 'copied %d session id%s\n' "$#" "$( (($# == 1)) || echo s)"
      else
        transcript::action text "$@"
      fi
      ;;
    view | text)
      if [[ "$action" == text || -n "${NO_COLOR:+x}" ]]; then colors=(--no-color); else transcript::colors c; fi
      {
        for id; do
          if [[ "${FZX_MODE:-log}" == sessions ]]; then
            CLAUDE_LOG_COLORS="$c" "$cmd" --session "$id" --kinds prompt,reply,recap --plain "${colors[@]}"
          else
            transcript::_entry_path path || { printf 'transcript: no session resolved\n' >&2; return 1; }
            CLAUDE_LOG_COLORS="$c" "$cmd" --file "$path" --show "$id" "${colors[@]}"
          fi
          printf '\n'
        done
      } > "${FZX_SESSION_DIR:-/tmp}/transcript_view.$$"
      if [[ "$action" == view ]]; then
        ${PAGER:-less -R} "${FZX_SESSION_DIR:-/tmp}/transcript_view.$$"
      else
        fzx::require builtin
        fzx::clip < "${FZX_SESSION_DIR:-/tmp}/transcript_view.$$" && printf 'copied %d entr%s\n' "$#" "$( (($# == 1)) && echo y || echo ies)"
      fi
      rm -f -- "${FZX_SESSION_DIR:-/tmp}/transcript_view.$$"
      ;;
    pane)
      [[ -n "${TMUX:-}" ]] || { printf 'transcript: pane needs tmux\n' >&2; return 1; }
      transcript::_session_id sid "${1:-}" || { printf 'transcript: no session resolved\n' >&2; return 1; }
      pane="$("$cmd" sessions --json --limit 500 2> /dev/null |
        command jq -r --arg s "$sid" '.[] | select(.session == $s and .live) | .tmux // empty' | command head -n1)"
      pane="${pane##*.}"
      [[ "$pane" == %* ]] || { printf 'transcript: the session is not running in tmux\n' >&2; return 1; }
      command tmux switch-client -t "$pane" \; select-window -t "$pane" \; select-pane -t "$pane" &&
        printf 'went to %s\n' "$pane"
      ;;
    *)
      printf 'transcript: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac
}

# transcript::transform <enter ID KIND | watch>
#   enter  an entry: view it in the pager; a session (sessions mode): its log as a screen of its own
#   watch  the reload watcher (transcript::watch_start runs it in a process group of its own)
transcript::transform() {
  case "${1:-}" in
    enter)
      [[ -n "${2:-}" ]] || return 0
      if [[ "${3:-}" == session ]]; then
        fzx::require nav
        fzx::nav goto transcript:log --session "$2"
      else
        fzx::require opts
        printf 'execute(%s)' "$(fzx::cb action view "$2")"
      fi
      ;;
    watch) transcript::watch "$FZX_SESSION_DIR/fzf.sock" "$FZX_SESSION_DIR/state/transcript_watch" ;;
    *)
      printf 'transcript: unknown transform: %s\n' "${1:-}" >&2
      return 2
      ;;
  esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" transcript
  transcript::action "$@"
fi
