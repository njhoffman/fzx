#!/usr/bin/env bash
# counter actions: record the call in $COUNTER_FILE.actions

counter::action() {
  printf '%s\n' "$*" >> "$COUNTER_FILE.actions"
  printf 'action stderr\n' >&2
  # noisy: COUNTER_NOISE lines on stderr (the log's cap)
  [[ "$1" == noisy ]] && for ((i = 0; i < ${COUNTER_NOISE:-0}; i++)); do printf 'noise %d\n' "$i" >&2; done
  # selfpause: fails after its own pause (the callback does not pause again)
  [[ "$1" == selfpause ]] && { fzx::pause 2; return; }
  [[ "$1" != fail ]]
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && counter::action "$@"
