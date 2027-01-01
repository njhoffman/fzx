#!/usr/bin/env bash
# transcript source: a Claude Code session's transcript as entries, newest first, from ~/.shell's claude-log
# (`claude-log --file PATH --kinds K,...`): rows "id<TAB>kind<TAB>display", id the entry's place in the
# transcript (stable while it grows, so --id-nth=1 keeps the focus across reloads).
# Args name the session: --session ID (a unique prefix will do), --pane PANE (the Claude in that tmux pane),
# --file PATH; none: the newest session of the current directory's project (the newest anywhere when it has none,
# which the header says: transcript::elsewhere). The first load resolves it to its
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

# transcript::elsewhere <var>: without a session named, claude-log takes the newest of the current directory's project
# (or of the nearest parent with one), else the newest anywhere: that one's directory, to say whose it is. Fails when
# the project has sessions of its own, or there is none at all
transcript::elsewhere() {
  local _te_dir="$PWD" _te_path="" _te_cwd
  while :; do
    compgen -G "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects/${_te_dir//[^A-Za-z0-9]/-}/*.jsonl" > /dev/null && return 1
    [[ -n "$_te_dir" && "$_te_dir" != / ]] || break
    _te_dir="${_te_dir%/*}" _te_dir="${_te_dir:-/}"
  done
  transcript::path _te_path || return 1
  # its directory as its records have it, else Claude Code's name for the project
  _te_cwd="$(command grep -m1 -o '"cwd":"[^"]*"' -- "$_te_path" 2> /dev/null | command head -n1)"
  _te_cwd="${_te_cwd#'"cwd":"'}" _te_cwd="${_te_cwd%'"'}"
  [[ -n "$_te_cwd" ]] || { _te_cwd="${_te_path%/*}" _te_cwd="${_te_cwd##*/}"; }
  fzx::tilde "$_te_cwd" "$1"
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
      command awk -F'\t' -v OFS='\t' '{ print $1, "session", $3 }' | fzx::glyphs_plain 3 |
      fzx::or_note 2 "no Claude Code sessions found ($cmd sessions lists none)"
    return 0
  fi
  if ! transcript::path path "$@"; then
    printf 'transcript: no Claude Code session found%s\n' "${*:+ for $*}" >&2
    return 1
  fi
  transcript::watch_start "$path"
  transcript::kinds kinds
  local t0="${EPOCHREALTIME//[.,]/}"
  CLAUDE_LOG_COLORS="${c:-}" "$cmd" --file "$path" --kinds "$kinds" "${colors[@]}" 2> /dev/null | command tac | fzx::glyphs_plain 3 |
    fzx::or_note 2 "nothing in the session yet$([[ "${FZX_MODE:-log}" == all ]] || echo " of what this mode lists")"
  # how long a load takes, for the watcher's pace (transcript::_hold)
  [[ -z "${FZX_SESSION_DIR:-}" || ! -d "$FZX_SESSION_DIR/state" ]] ||
    printf '%s\n' "$((${EPOCHREALTIME//[.,]/} - t0))" > "$FZX_SESSION_DIR/state/transcript_load_us"
}

# transcript::_hold <fd> <last post, us> <list file>: wait until the next reload is due: at least
# FZX_TRANSCRIPT_WATCH_GAP seconds (default 2) after the last one, and twice as long as the last load took
# (state/transcript_load_us, beside the list file), so a session being worked in does not keep a core busy on a
# long transcript. Writes in the meantime are read and dropped (inotify, with fd), and the reload after the wait
# takes them in. Without an fd it sleeps
transcript::_hold() {
  local fd="$1" last="$2" load=0 gap now left
  [[ -r "${3%/*}/transcript_load_us" ]] && read -r load < "${3%/*}/transcript_load_us"
  [[ "$load" =~ ^[0-9]+$ ]] || load=0
  gap="$(command awk -v g="${FZX_TRANSCRIPT_WATCH_GAP:-2}" 'BEGIN { printf "%d", g * 1000000 }')"
  ((2 * load > gap)) && gap=$((2 * load))
  while :; do
    now="${EPOCHREALTIME//[.,]/}" left=$((last + gap - now))
    ((left > 0)) || return 0
    printf -v left '%d.%06d' $((left / 1000000)) $((left % 1000000))
    if [[ -n "$fd" ]]; then
      read -r -t "$left" -u "$fd" _ || (($? > 128)) || return 0
    else
      sleep "$left"
    fi
  done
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
# size every FZX_TRANSCRIPT_WATCH_POLL seconds. Reloads are paced by transcript::_hold
transcript::watch() {
  local sock="$1" path reload act fd inotify size now last=0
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
        transcript::_hold "$fd" "$last" "$2"
        transcript::_follow "$sock" "$reload" act
        transcript::_post "$sock" "$act" || break
        last="${EPOCHREALTIME//[.,]/}"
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
      transcript::_hold "" "$last" "$2"
      size="$(command stat -c %s -- "$path" 2> /dev/null)"
      transcript::_follow "$sock" "$reload" act
      transcript::_post "$sock" "$act" || break
      last="${EPOCHREALTIME//[.,]/}"
    done
  fi
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" transcript
  transcript::source "$@"
fi
