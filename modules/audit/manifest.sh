#!/usr/bin/env bash
# audit menu entries, when the audit CLI is on PATH

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

audit::manifest() {
  fzx::entry audit "Tasks from this machine's audit"
  fzx::entry audit:findings "Findings of every audit scan"
  fzx::entry audit:repos "Repositories, as audit sees them"
  fzx::entry audit:scripts "Your scripts and what they do (audit)"
  fzx::entry audit:bins "Loose binaries (audit)"
  fzx::entry audit:runtimes "Language runtimes (audit)"
  fzx::entry audit:configs "Orphaned configs (audit)"
  fzx::entry audit:runs "Saved audit runs"
  fzx::entry audit:fixes "What got fixed (audit)"
}

audit::applicable() { audit::has; }

# audit::summary <target>: counts from audit's saved scans (a local database). Findings (every command read)
# and runtimes (a look at the machine) are too slow for it
audit::summary() {
  local mode="${1#audit}" out word
  local -a args
  mode="${mode#:}"
  mode="${mode:-tasks}"
  case "$mode" in
    tasks) word="open task" ;;
    repos) word=repository ;;
    scripts) word=script ;;
    bins) word=binary ;;
    configs) word=orphan ;;
    *) return 0 ;;
  esac
  FZX_TOGGLES="" audit::args "$mode" args
  out="$(command audit "${args[@]}" 2> /dev/null)" || return 0
  fzx::plural "$(grep -c . <<< "$out")" "$word" "$([[ "$word" == *y ]] && printf '%sies' "${word%y}")"
  printf '\n'
}

# the machine's, not the directory's
audit::summary_global() { :; }
