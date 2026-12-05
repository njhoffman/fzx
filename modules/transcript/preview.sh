#!/usr/bin/env bash
# transcript preview: an entry is `claude-log --show ID` (a prompt with its turn, a reply with the tool calls after
# it, a tool call's input and result); a session (sessions mode) its title, directory and latest conversation

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

transcript::preview() {
  local id="${1:-}" kind="${2:-}" cmd path c="" colors=() b=$'\e[1m' d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m'
  [[ -n "$id" ]] || return 0
  cmd="$(transcript::cmd)" || { printf 'claude-log is not installed\n'; return 0; }
  if [[ -n "${NO_COLOR:+x}" ]]; then colors=(--no-color) b="" d="" r=""; else transcript::colors c; fi
  if [[ "$kind" == session ]]; then
    path="$("$cmd" --session "$id" --path 2> /dev/null)" || { printf 'no transcript for %s\n' "$id"; return 0; }
    printf '%s%s%s\n%s%s%s\n\n' "$b" "$id" "$r" "$d" "${path/#"$HOME"/\~}" "$r"
    CLAUDE_LOG_COLORS="$c" "$cmd" --file "$path" --kinds prompt,reply,recap --plain "${colors[@]}" 2> /dev/null |
      command tail -n "${FZF_PREVIEW_LINES:-40}" | fzx::glyphs_plain
    return 0
  fi
  if [[ -n "${FZX_SESSION_DIR:-}" ]]; then
    fzx::require session
    fzx::state_get transcript_path path 2> /dev/null || path=""
  fi
  [[ -n "${path:-}" ]] || { printf 'transcript: no session resolved yet\n'; return 0; }
  CLAUDE_LOG_COLORS="$c" "$cmd" --file "$path" --show "$id" "${colors[@]}" 2>&1 | fzx::glyphs_plain
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" transcript
  transcript::preview "$@"
fi
