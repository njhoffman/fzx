#!/usr/bin/env bash
# transcript menu entries, where claude-log (~/.shell) is installed

transcript::manifest() {
  fzx::entry transcript "Claude Code session: the conversation"
  fzx::entry transcript:sessions "Claude Code sessions"
}

transcript::applicable() {
  command -v "${FZX_TRANSCRIPT_CMD:-claude-log}" > /dev/null
}

# transcript::summary <target>: how many Claude Code sessions are running: Claude Code's sessions files
# (<pid>.json) whose process is alive, without reading a transcript
transcript::summary() {
  local f pid n=0
  for f in "${CLAUDE_CONFIG_DIR:-$HOME/.claude}"/sessions/*.json; do
    [[ -f "$f" ]] || continue
    pid="${f##*/}" pid="${pid%.json}"
    [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2> /dev/null && ((n++))
  done
  printf '%d running\n' "$n"
}

# the summaries are cached once for every directory: they describe the machine's sessions
transcript::summary_global() { :; }
