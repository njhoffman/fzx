#!/usr/bin/env bash
# transcript preview: an entry is `claude-log --show ID` (a prompt with its turn, a reply with the tool calls after
# it, a tool call's input and result; cached while the transcript keeps its size); a session (sessions mode) its
# title, directory and latest conversation (from the transcript's last few MB)

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

transcript::preview() {
  local id="${1:-}" kind="${2:-}" cmd path c="" colors=() b=$'\e[1m' d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m'
  [[ -n "$id" ]] || return 0
  cmd="$(transcript::cmd)" || { printf 'claude-log is not installed\n'; return 0; }
  if [[ -n "${NO_COLOR:+x}" ]]; then colors=(--no-color) b="" d="" r=""; else transcript::colors c; fi
  if [[ "$kind" == session ]]; then
    path="$("$cmd" --session "$id" --path 2> /dev/null)" || { printf 'no transcript for %s\n' "$id"; return 0; }
    printf '%s%s%s\n%s%s%s\n\n' "$b" "$id" "$r" "$d" "$(fzx::tilde "$path")" "$r"
    transcript::_latest "$cmd" "$path" "$c" "${colors[@]}" | fzx::glyphs_plain
    return 0
  fi
  if [[ -n "${FZX_SESSION_DIR:-}" ]]; then
    fzx::require session
    fzx::state_get transcript_path path 2> /dev/null || path=""
  fi
  [[ -n "${path:-}" ]] || { printf 'transcript: no session resolved yet\n'; return 0; }
  transcript::_show "$cmd" "$path" "$id" "$c" "${colors[@]}"
}

# transcript::_latest <cmd> <path> <colors> [args...]: the conversation's last FZF_PREVIEW_LINES lines. A long
# transcript is read from its last FZX_TRANSCRIPT_TAIL_BYTES (4 MB; all of a 100 MB one costs seconds), and whole
# only when that part holds fewer lines than the preview shows
transcript::_latest() {
  local cmd="$1" path="$2" c="$3" n="${FZF_PREVIEW_LINES:-40}" max="${FZX_TRANSCRIPT_TAIL_BYTES:-4000000}" size tmp out
  shift 3
  size="$(command stat -c %s -- "$path" 2> /dev/null)" || size=0
  if ((size > max)) && fzx::mktemp tmp; then
    # the first line is cut part way: dropped
    command tail -c "$max" -- "$path" | command tail -n +2 > "$tmp"
    out="$(CLAUDE_LOG_COLORS="$c" "$cmd" --file "$tmp" --kinds prompt,reply,recap --plain "$@" 2> /dev/null | command tail -n "$n")"
    rm -f -- "$tmp"
    if (($(command wc -l <<< "$out") >= n)); then
      printf '%s\n' "$out"
      return 0
    fi
  fi
  CLAUDE_LOG_COLORS="$c" "$cmd" --file "$path" --kinds prompt,reply,recap --plain "$@" 2> /dev/null | command tail -n "$n"
}

# transcript::_show <cmd> <path> <id> <colors> [args...]: `claude-log --show ID`, kept in the session dir while the
# transcript keeps its size (it reads the whole file: seconds on a long one, on every focus change)
transcript::_show() {
  local cmd="$1" path="$2" id="$3" c="$4" key="" cache="" line out tmp
  shift 4
  if [[ -n "${FZX_SESSION_DIR:-}" && -d "$FZX_SESSION_DIR" ]]; then
    key="$(command stat -c %s -- "$path" 2> /dev/null) ${FZF_PREVIEW_COLUMNS:-} $*"
    cache="$FZX_SESSION_DIR/transcript_show/${id//[^A-Za-z0-9_.-]/_}"
    if [[ -f "$cache" ]] && IFS= read -r line < "$cache" && [[ "$line" == "$key" ]]; then
      command tail -n +2 -- "$cache"
      return 0
    fi
  fi
  if ! out="$(CLAUDE_LOG_COLORS="$c" "$cmd" --file "$path" --show "$id" "$@" 2>&1)"; then
    printf '%s\n' "$out" | fzx::glyphs_plain
    return 0
  fi
  out="$(printf '%s\n' "$out" | fzx::glyphs_plain)"
  printf '%s\n' "$out"
  [[ -n "$cache" ]] && mkdir -p -- "${cache%/*}" 2> /dev/null && fzx::mktemp tmp || return 0
  printf '%s\n%s\n' "$key" "$out" > "$tmp" && mv -f -- "$tmp" "$cache"
  rm -f -- "$tmp"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" transcript
  transcript::preview "$@"
fi
