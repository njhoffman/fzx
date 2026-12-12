#!/usr/bin/env bash
# systemd menu entries

systemd::manifest() {
  fzx::entry systemd "User services"
  fzx::entry systemd:system "System services"
  fzx::entry systemd:failed "Failed services (user and system)"
  fzx::entry systemd:timers "Timers (user and system)"
  fzx::entry systemd:sockets "Sockets (user and system)"
}

# only on systemd hosts; the failed entry only when something has failed
systemd::applicable() {
  [[ -d /run/systemd/system ]] && command -v systemctl > /dev/null || return 1
  [[ "$1" != systemd:failed ]] && return 0
  [[ -n "$(SYSTEMD_COLORS=0 systemctl --system --failed --no-legend --plain --no-pager 2> /dev/null)" ||
    -n "$(SYSTEMD_COLORS=0 systemctl --user --failed --no-legend --plain --no-pager 2> /dev/null)" ]]
}

systemd::summary() {
  local manager=user n f
  [[ "$1" == systemd:system ]] && manager=system
  case "$1" in
    systemd:failed)
      n="$(SYSTEMD_COLORS=0 systemctl --system list-units --state=failed --no-legend --plain --no-pager | wc -l)"
      f="$(SYSTEMD_COLORS=0 systemctl --user list-units --state=failed --no-legend --plain --no-pager | wc -l)"
      printf '%s system, %s user\n' "${n// /}" "${f// /}"
      return 0
      ;;
    systemd:timers)
      n="$(SYSTEMD_COLORS=0 systemctl --system list-timers --no-legend --plain --no-pager | wc -l)"
      f="$(SYSTEMD_COLORS=0 systemctl --user list-timers --no-legend --plain --no-pager | wc -l)"
      printf '%s system, %s user\n' "${n// /}" "${f// /}"
      return 0
      ;;
    systemd:sockets)
      n="$(SYSTEMD_COLORS=0 systemctl --system list-sockets --no-legend --plain --no-pager | wc -l)"
      f="$(SYSTEMD_COLORS=0 systemctl --user list-sockets --no-legend --plain --no-pager | wc -l)"
      printf '%s system, %s user\n' "${n// /}" "${f// /}"
      return 0
      ;;
  esac
  n="$(SYSTEMD_COLORS=0 systemctl "--$manager" list-units --type=service --state=running --no-legend --plain --no-pager | wc -l)"
  f="$(SYSTEMD_COLORS=0 systemctl "--$manager" list-units --type=service --state=failed --no-legend --plain --no-pager | wc -l)"
  printf '%s running, %s failed\n' "${n// /}" "${f// /}"
}

# the summaries are cached once for every directory: they describe the machine, not the directory
systemd::summary_global() { :; }

# systemd::detect: piped systemctl output: list-units or list-unit-files (their UNIT header, or most of the first
# lines a unit name after the state mark); shown in the user manager's mode when most of the units are the user
# manager's, else the system's
systemd::detect() {
  local l n=0 hit=0 user=0 units=() u known
  while IFS= read -r l; do
    while [[ "$l" =~ $'\e'\[[0-9\;:]*m ]]; do l="${l/"${BASH_REMATCH[0]}"/}"; done
    [[ -n "${l// /}" ]] || continue
    [[ "$l" =~ ^[[:space:]]*UNIT[[:space:]] ]] && continue
    n=$((n + 1))
    if u="$(systemd::_unit_of "$l")"; then
      hit=$((hit + 1))
      units+=("$u")
    fi
  done
  ((n && hit * 4 >= n * 3)) || return 1
  # shellcheck source=./source.sh
  declare -F systemd::_user_units > /dev/null || source "$(dirname "${BASH_SOURCE[0]}")/source.sh"
  known="$(systemd::_user_units)"
  for u in "${units[@]}"; do
    grep -qxF -- "$u" <<< "$known" && user=$((user + 1))
  done
  ((user * 2 > ${#units[@]})) && printf 'user' || printf 'system'
}

# systemd::_unit_of <line>: the unit a systemctl line starts with (after a ● or * mark), printed; fails for none
systemd::_unit_of() {
  [[ "$1" =~ ^[[:space:]]*([●*×○↻]?[[:space:]]*)([^[:space:]]+\.(service|socket|timer|target|mount|automount|path|scope|slice|device|swap))([[:space:]]|$) ]] ||
    return 1
  printf '%s' "${BASH_REMATCH[2]}"
}

