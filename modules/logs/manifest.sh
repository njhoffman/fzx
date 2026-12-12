#!/usr/bin/env bash
# logs menu entries

logs::manifest() {
  fzx::entry logs "Log files, most recently written first"
  fzx::entry logs:units "Journals of running and failed services"
  fzx::entry logs:docker "Docker container logs"
}

logs::applicable() {
  case "$1" in
    logs:units) command -v journalctl > /dev/null ;;
    logs:docker) command -v docker > /dev/null ;;
    *) return 0 ;;
  esac
}

logs::summary() {
  local n
  case "$1" in
    logs:units)
      n="$(SYSTEMD_COLORS=0 systemctl --failed --no-legend --plain --no-pager 2> /dev/null | wc -l)"
      printf '%s\n' "$(fzx::plural "$n" 'failed system unit')"
      ;;
    logs:docker)
      n="$(docker ps -q 2> /dev/null | wc -l)" || return 1
      printf '%s\n' "$(fzx::plural "$n" 'running container')"
      ;;
    logs)
      # shellcheck source=./source.sh
      source "$(dirname "${BASH_SOURCE[0]}")/source.sh"
      n="$(logs::source_files | wc -l)"
      printf '%s\n' "$(fzx::plural "$n" 'log file')"
      ;;
  esac
}

# the summaries are cached once for every directory: they describe the machine, not the directory
logs::summary_global() { :; }

# logs::detect: piped journal lines (journalctl's short and short-iso output: a time, the host, IDENT[PID]:), most
# of the first lines one; shown as the units mode, each line following its identifier's journal
logs::detect() {
  local l n=0 hit=0
  while IFS= read -r l; do
    while [[ "$l" =~ $'\e'\[[0-9\;:]*m ]]; do l="${l/"${BASH_REMATCH[0]}"/}"; done
    [[ -n "$l" && "$l" != "-- "* ]] || continue
    n=$((n + 1))
    logs::_journal_ident "$l" > /dev/null && hit=$((hit + 1))
  done
  ((n && hit * 4 >= n * 3)) || return 1
  printf 'units'
}

# logs::_journal_ident <line>: the identifier of a journal line (`Dec 11 20:10:06 host ident[1]: text`, or its
# ISO time), printed; fails for another line
logs::_journal_ident() {
  local re='^([A-Z][a-z]{2} [ 0-9][0-9] [0-9:]{8}(\.[0-9]+)?|[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+([+-][0-9:]+|Z)?) [^ ]+ ([^ []+)(\[[0-9]+\])?: '
  [[ "$1" =~ $re ]] || return 1
  printf '%s' "${BASH_REMATCH[4]}"
}
