#!/usr/bin/env bash
# log: append-only log shared by all sessions; each line is tagged with session id and pid.

declare -gA _FZX_LOG_LEVELS=([debug]=0 [info]=1 [warn]=2 [error]=3)
FZX_LOG_LEVEL="${FZX_LOG_LEVEL:-info}"
FZX_LOG_FILE="${FZX_LOG_FILE:-$FZX_STATE_DIR/fzx.log}"
export FZX_LOG_LEVEL FZX_LOG_FILE

[[ -d "${FZX_LOG_FILE%/*}" ]] || mkdir -p "${FZX_LOG_FILE%/*}" 2> /dev/null

# fzx::log_args <args...>: the arguments as the log may hold them, into FZX_LOGGED: themselves, or how many there
# are where they are private (FZX_LOG_ARGS=0, or a session of such a module or opened from one: meta/private)
fzx::log_args() {
  # shellcheck disable=SC2034  # read by the callers
  if [[ "${FZX_LOG_ARGS:-1}" == 0 || "${_FZX_PRIVATE:-0}" == 1 ]]; then FZX_LOGGED="($# args)"; else FZX_LOGGED="$*"; fi
}

# fzx::log <debug|info|warn|error> <message...>
fzx::log() {
  local level="$1"
  shift
  ((${_FZX_LOG_LEVELS[$level]:-1} >= ${_FZX_LOG_LEVELS[$FZX_LOG_LEVEL]:-1})) || return 0
  local us="${EPOCHREALTIME#*[.,]}"
  # stderr first: a log file that cannot be opened (its directory gone) is silent
  printf '%(%F %T)T.%s %-16s %-7s %-5s %s\n' -1 "${us:0:3}" "${FZX_SESSION:--}" "$BASHPID" "$level" "$*" \
    2> /dev/null >> "$FZX_LOG_FILE"
  return 0
}
