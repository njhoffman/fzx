#!/usr/bin/env bash
# ps menu entries

ps::manifest() {
  fzx::entry ps "Your processes, busiest first"
  fzx::entry ps:all "All processes, busiest first"
  fzx::entry ps:tree "Process tree"
}

# ps::summary <target>: process counts straight from /proc (no ps scan, no fork per process)
ps::summary() {
  local dir n=0 mine=0
  for dir in /proc/[0-9]*; do
    n=$((n + 1))
    [[ -O "$dir" ]] && mine=$((mine + 1))
  done
  case "$1" in
    ps) printf '%s of yours, %s total\n' "$mine" "$n" ;;
    *) printf '%s\n' "$(fzx::plural "$n" process processes)" ;;
  esac
}

# the summaries are cached once for every directory: they describe the machine, not the directory
ps::summary_global() { :; }

# ps::detect: piped input: ps-like output (a header with a PID column) or lines that start with a pid of a
# running process followed by its name (pgrep -a); bare numbers are not taken (seq's are pids too). Shown as all
# processes
ps::detect() {
  local l first=1 n=0 hit=0 pid rest comm
  while IFS= read -r l; do
    if ((first)); then
      first=0
      [[ " $l " =~ \ PID\  ]] && { printf 'all'; return 0; }
    fi
    [[ -n "$l" ]] || continue
    n=$((n + 1))
    pid="${l#"${l%%[![:space:]]*}"}"
    rest="${pid#*[[:space:]]}"
    pid="${pid%%[[:space:]]*}"
    # a running process's pid followed by its name (pgrep -a, pidof's word): a bare number could be anything (seq)
    [[ "$pid" =~ ^[0-9]+$ && "$rest" != "$pid" && -r "/proc/$pid/comm" ]] || continue
    comm="$(< "/proc/$pid/comm")"
    [[ -n "$comm" && "$rest" == *"${comm:0:15}"* ]] && hit=$((hit + 1))
  done
  ((n && hit * 4 >= n * 3)) || return 1
  printf 'all'
}
