#!/usr/bin/env bash
# cron: crontab entries with their next run, anacron's and run-parts jobs.
# Crontab entries with their next run, anacron's jobs and the run-parts scripts.
# `fzx -m cron[:user|:system|:scripts]`; with a cached sudo the other users' crontabs are listed too.
# ctrl-e edits, alt-d disables or enables an entry (or a script), alt-enter runs one now as cron would.
# Enter prints the commands (scripts: their paths).

FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"

# shellcheck disable=SC2034  # FZX_ACTION_ARGS_FOR: read by lib/actions.sh
cron::opts() {
  FZX_OPTS+=(
    --delimiter=$'\t'
    --with-nth=3
    --accept-nth=2
    --tiebreak=index
    --preview "$(fzx::cb preview '{s1}')"
    "--preview-window=down,50%,nohidden"
  )
  FZX_ACTION_ARGS_FOR['copy']='{+s2}'
  # with the commands as listed: another entry may be on the line by now
  FZX_ACTION_ARGS_FOR['disable']='{+s1} -- {+s2}'
  FZX_ACTION_ARGS_FOR['run']='{+s1} -- {+s2}'
}

fzx::module_main "$@"
