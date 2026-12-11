#!/usr/bin/env bash
# transcript source: a Claude Code session's transcript as entries, newest first, from ~/.shell's claude-log
# (`claude-log --file PATH --kinds K,...`): rows "id<TAB>kind<TAB>display", id the entry's place in the
# transcript (stable while it grows, so --id-nth=1 keeps the focus across reloads).
# Args name the session: --session ID (a unique prefix will do), --pane PANE (the Claude in that tmux pane),
# --file PATH; none: the newest session of the current directory's project. The first load resolves it to its
# transcript and keeps that in state/transcript_path, so a newer session starting there later does not take the
# list over.
# Modes: log (prompts, replies, recaps, compactions), prompts (prompts only), all (every kind), sessions (recent
# sessions: "id<TAB>session<TAB>display"). Toggles add kinds in log and prompts: notices, tools, turns.
# While the session writes, a watcher reloads the list (transcript::watch_start).

# transcript::cmd: the claude-log command, or fails when it is not installed
transcript::cmd() {
  local c="${FZX_TRANSCRIPT_CMD:-claude-log}"
  command -v "$c" > /dev/null || return 1
  printf '%s' "$c"
}

# transcript::colors <var>: CLAUDE_LOG_COLORS from FZX_COLORS (kind=SGR,...), dim and time from fzx's dim
transcript::colors() {
  local _k _c="" _v
  for _k in prompt reply recap notice tool; do
    _v="${FZX_COLORS[transcript_$_k]:-}"
    [[ -n "$_v" ]] && _c+="$_k=$_v,"
  done
  _v="${FZX_COLORS[dim]:-38;5;244}"
  _c+="time=$_v,dim=$_v,turn=$_v,compact=$_v"
  printf -v "$1" '%s' "$_c"
}

# transcript::path <var> [args...]: the transcript the args name, kept in the session's state after the first
# load; fails when there is none
transcript::path() {
  local _tp_var="$1" _tp_p="" _tp_cmd
  shift
  if [[ -n "${FZX_SESSION_DIR:-}" && -d "$FZX_SESSION_DIR/state" ]]; then
    fzx::require session
    fzx::state_get transcript_path _tp_p 2> /dev/null || _tp_p=""
  fi
  if [[ -z "$_tp_p" || ! -f "$_tp_p" ]]; then
    _tp_cmd="$(transcript::cmd)" || return 1
    _tp_p="$("$_tp_cmd" "$@" --path 2> /dev/null)" || return 1
    [[ -n "$_tp_p" ]] || return 1
    [[ -n "${FZX_SESSION_DIR:-}" && -d "$FZX_SESSION_DIR/state" ]] && fzx::state_set transcript_path "$_tp_p"
  fi
  printf -v "$_tp_var" '%s' "$_tp_p"
}

# transcript::kinds <var>: the kinds the mode and toggles list
transcript::kinds() {
  local _k t=" ${FZX_TOGGLES:-} "
  case "${FZX_MODE:-log}" in
    all) _k=prompt,reply,recap,notice,tool,turn,compact ;;
    prompts) _k=prompt ;;
    *) _k=prompt,reply,recap,compact ;;
  esac
  if [[ "${FZX_MODE:-log}" != all ]]; then
    [[ "$t" == *" notices "* ]] && _k+=,notice
    [[ "$t" == *" tools "* ]] && _k+=,tool
    [[ "$t" == *" turns "* ]] && _k+=,turn
  fi
  printf -v "$1" '%s' "$_k"
}

transcript::source() {
  local cmd path kinds colors=() c
  cmd="$(transcript::cmd)" || { printf 'transcript: claude-log is not installed (FZX_TRANSCRIPT_CMD)\n' >&2; return 2; }
  if [[ -n "${NO_COLOR:+x}" ]]; then colors=(--no-color); else transcript::colors c; fi
  if [[ "${FZX_MODE:-log}" == sessions ]]; then
    transcript::watch_start ""
    "$cmd" sessions --tsv --limit "${FZX_TRANSCRIPT_SESSIONS:-60}" 2> /dev/null |
      command awk -F'\t' -v OFS='\t' '{ print $1, "session", $3 }' | fzx::glyphs_plain 3
    return 0
  fi
  if ! transcript::path path "$@"; then
    printf 'transcript: no Claude Code session found%s\n' "${*:+ for $*}" >&2
    return 1
  fi
  transcript::watch_start "$path"
  transcript::kinds kinds
  CLAUDE_LOG_COLORS="${c:-}" "$cmd" --file "$path" --kinds "$kinds" "${colors[@]}" 2> /dev/null | command tac | fzx::glyphs_plain 3
}

# transcript::watch_start <path>: in a session, the watcher that reloads the list as the transcript grows
# (transcript::watch), in a process group of its own recorded in state/bg_pgid, which leaving the screen ends
# (fzx::bg_stop). One already following the same file is kept; no path (sessions) stops it.
# FZX_TRANSCRIPT_WATCH=0: none
transcript::watch_start() {
  [[ "${FZX_TRANSCRIPT_WATCH:-1}" == 1 && -n "${FZX_SESSION_DIR:-}" && -d "$FZX_SESSION_DIR/state" ]] || return 0
  local list="$FZX_SESSION_DIR/state/transcript_watch"
  fzx::require session
  if [[ -n "$1" ]] && fzx::bg_alive "$FZX_SESSION_DIR" && [[ -f "$list" && "$(< "$list")" == "$1" ]]; then
    return 0
  fi
  fzx::bg_stop "$FZX_SESSION_DIR"
  [[ -n "$1" ]] || return 0
  printf '%s\n' "$1" > "$list"
  setsid "$FZX_BIN" _cb transform watch < /dev/null > /dev/null 2>&1 &
  printf '%s' "$!" > "$FZX_SESSION_DIR/state/bg_pgid"
  # out of the job table: a bare wait in a subshell of this one would spin on it (bash 5.3)
  disown
}

# transcript::_post <socket> <action>: the action to the fzf listening there
transcript::_post() {
  command curl -s -m 2 --unix-socket "$1" -X POST http://localhost --data-binary "$2" > /dev/null 2>&1
}

# transcript::_follow <socket> <reload action> <var>: what to post when the file grew. With the cursor on the
# newest entry and no query, the reload moves to the new newest one (first); otherwise the focused entry is
# kept (track-current), so reading an older entry is never interrupted
transcript::_follow() {
  local _state _pos _q
  _state="$(command curl -s -m 2 --unix-socket "$1" 'http://localhost?limit=0' 2> /dev/null)"
  _pos="$(command jq -r '.position // empty' <<< "$_state" 2> /dev/null)"
  _q="$(command jq -r '.query // empty' <<< "$_state" 2> /dev/null)"
  if [[ "$_pos" == 0 && -z "$_q" ]]; then
    printf -v "$3" '%s+first' "$2"
  else
    printf -v "$3" 'track-current+%s' "$2"
  fi
}

# transcript::watch <fzf socket> <list file>: until the socket goes, a reload when the transcript named in the
# list file grows (Claude Code appends to it). inotifywait on the file (FZX_TRANSCRIPT_WATCH_INOTIFY=0: skip
# it), a burst of writes (a turn streams several records) collapsed into one reload; without it, the file's
# size every FZX_TRANSCRIPT_WATCH_POLL seconds
transcript::watch() {
  local sock="$1" path reload act fd inotify size now
  path="$(command head -n1 -- "$2" 2> /dev/null)"
  [[ -f "$path" ]] || return 0
  fzx::require opts
  reload="reload-sync($(fzx::cb source))"
  if [[ "${FZX_TRANSCRIPT_WATCH_INOTIFY:-1}" == 1 ]] && command -v inotifywait > /dev/null; then
    exec {fd}< <(exec inotifywait -m -e modify -e close_write --format '%e' -- "$path" 2>&1)
    inotify=$!
    # it says when it has set its watch
    while read -r -t 10 -u "$fd" now && [[ "$now" != "Watches established"* ]]; do :; done
    [[ -z "${FZX_WATCH_READY:-}" ]] || : > "$FZX_WATCH_READY"
    while [[ -S "$sock" ]]; do
      if read -r -t 10 -u "$fd" _; then
        while read -r -t 0.5 -u "$fd" _; do :; done
        transcript::_follow "$sock" "$reload" act
        transcript::_post "$sock" "$act" || break
      elif (($? <= 128)); then
        break
      fi
    done
    # it ends by itself only when it next has something to say
    kill "$inotify" 2> /dev/null
    exec {fd}<&-
  else
    size="$(command stat -c %s -- "$path" 2> /dev/null)"
    # the tests wait for this file
    [[ -z "${FZX_WATCH_READY:-}" ]] || : > "$FZX_WATCH_READY"
    while [[ -S "$sock" ]]; do
      sleep "${FZX_TRANSCRIPT_WATCH_POLL:-2}"
      now="$(command stat -c %s -- "$path" 2> /dev/null)"
      [[ "$now" == "$size" ]] && continue
      size="$now"
      transcript::_follow "$sock" "$reload" act
      transcript::_post "$sock" "$act" || break
    done
  fi
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" transcript
  transcript::source "$@"
fi
