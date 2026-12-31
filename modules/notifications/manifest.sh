#!/usr/bin/env bash
# notifications menu entries, where notifyd shows the desktop's notifications

notifications::manifest() {
  fzx::entry notifications "Past notifications"
  fzx::entry notifications:open "Open notifications"
}

notifications::applicable() {
  command -v notifyd > /dev/null && command -v jq > /dev/null
}

# notifications::summary <target>: how many, and whether they are paused; nothing when notifyd does not run
notifications::summary() {
  local out n paused
  out="$(notifyd ctl status 2> /dev/null)" || return 0
  n="$(awk -v k="$([[ "$1" == *:open ]] && echo displayed || echo history)" '$1 == k { print $2 }' <<< "$out")"
  paused="$(awk '$1 == "paused" { print $2 }' <<< "$out")"
  [[ -n "$n" ]] || return 0
  if [[ "$1" == *:open ]]; then printf '%s on screen' "$n"; else fzx::plural "$n" notification; fi
  [[ "$paused" != True ]] || printf ', paused'
}

# the desktop's, not the directory's
notifications::summary_global() { :; }
