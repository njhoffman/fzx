#!/usr/bin/env bash
# ssh menu entry, where ssh is installed and a host is known

ssh::manifest() { fzx::entry ssh "SSH hosts: connect, send, fetch"; }

ssh::applicable() {
  command -v ssh > /dev/null || return 1
  # shellcheck source=./source.sh
  source "$(dirname "${BASH_SOURCE[0]}")/source.sh" || :
  # the config and known_hosts are quick to read; the shell history's query (most of a second) only when
  # neither names a host
  [[ -n "$({ ssh::from_config; ssh::from_known_hosts; } | head -n 1)" ]] || [[ -n "$(ssh::from_history | head -n 1)" ]]
}

# ssh::summary: how many hosts, and the last one used
ssh::summary() {
  # shellcheck source=./source.sh
  source "$(dirname "${BASH_SOURCE[0]}")/source.sh" || :
  ssh::hosts | LC_ALL=C sort -t$'\t' -k4,4nr | awk -F'\t' "$FZX_AWK_PLURAL"'
    { n++ } NR == 1 && $4 > 0 { last = $1 }
    END { printf "%s%s\n", plural(n, "host"), (last != "" ? ", last: " last : "") }'
}

# the summaries are cached once for every directory: they describe the machine, not the directory
ssh::summary_global() { :; }

# ssh::detect: piped user@host lists (ssh://user@host:port too), one destination a line (a trailing comment or
# text after a space allowed), most of the first lines one; shown as the hosts
ssh::detect() {
  local l n=0 hit=0
  while IFS= read -r l; do
    while [[ "$l" =~ $'\e'\[[0-9\;:]*m ]]; do l="${l/"${BASH_REMATCH[0]}"/}"; done
    [[ -n "${l// /}" ]] || continue
    n=$((n + 1))
    [[ "$l" =~ ^[[:space:]]*(ssh://)?[A-Za-z0-9._-]+@[A-Za-z0-9.-]+(:[0-9]+)?([[:space:]]|$) ]] && hit=$((hit + 1))
  done
  ((n && hit * 4 >= n * 3)) || return 1
  printf 'hosts'
}

