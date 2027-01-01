#!/usr/bin/env bash
# network actions on the selected ids of the current mode; an action that does not apply to the mode says
# so and does nothing.

# network::_kill <PID/PROTO/PORT>: SIGTERM to the process (one of an id's PID,PID,...): as you when it is yours, else through sudo; a
# port whose process is not visible goes to `sudo fuser -k`. One that has ended since the list was read is said to be gone
network::_kill() {
  local pid="${1%%/*}" rest="${1#*/}" err
  if [[ "$pid" =~ ^[0-9]+$ ]]; then
    if err="$(LC_ALL=C && kill -0 "$pid" 2>&1)"; then
      kill -TERM -- "$pid"
    elif [[ "$err" == *"No such process"* ]]; then
      printf 'network: process %s has ended: reload the list\n' "$pid" >&2
      return 1
    else
      command sudo kill -TERM -- "$pid"
    fi
  else
    # PROTO/PORT -> PORT/PROTO, as fuser takes it
    command sudo fuser -k -TERM "${rest#*/}/${rest%%/*}"
  fi
}

# network::_wifi_device: the first wifi device NetworkManager has
network::_wifi_device() {
  command nmcli -t -f DEVICE,TYPE device | awk -F: '$2 == "wifi" { print $1; exit }'
}

# network::action <action> <id...>
network::action() {
  local action="${1:-}" mode="${FZX_MODE:-ports}" id ssid pid pids rc=0
  local -A sent=()
  shift
  case "$action:$mode" in
    kill:ports | kill:connections)
      for id in "$@"; do
        # by its port, fuser would also end the server there and everyone else's connection to it
        if [[ "$mode" == connections && "${id%%/*}" == - ]]; then
          printf 'network: no visible process for this connection (%s): turn on root first\n' "${id#-/}" >&2
          rc=1
          continue
        fi
        # a process has a row per port and connection: one signal; a shared port has several processes
        if [[ "$id" =~ ^[0-9,]+/ ]]; then
          IFS=, read -ra pids <<< "${id%%/*}"
          for pid in "${pids[@]}"; do
            [[ -z "${sent[$pid]:-}" ]] || continue
            sent[$pid]=1
            network::_kill "$pid/${id#*/}" || rc=$?
          done
        else
          network::_kill "$id" || rc=$?
        fi
      done
      ;;
    connect:wifi)
      id="${1:-}"
      ssid="$(command nmcli -e no -g SSID device wifi list bssid "$id" --rescan no 2> /dev/null | head -1)"
      if [[ -n "$ssid" ]] && grep -qxF -- "$ssid" <<< "$(command nmcli -e no -g NAME connection show)"; then
        # the access point picked, not the one NetworkManager likes best
        command nmcli connection up id "$ssid" ap "$id" || rc=$?
      else
        command nmcli --ask device wifi connect "$id" || rc=$?
      fi
      ;;
    disconnect:wifi)
      command nmcli device disconnect "$(network::_wifi_device)" || rc=$?
      ;;
    rescan:wifi) if command nmcli device wifi rescan; then sleep 2; else rc=$?; fi ;;
    rescan:services) rm -f -- "$FZX_CACHE_DIR/network/services" ;;
    open:services)
      local type addr port scheme
      for id in "$@"; do
        IFS='|' read -r type _ addr port <<< "$id"
        case "$type" in
          _http._tcp) scheme=http ;; _https._tcp) scheme=https ;;
          *) printf 'network: %s is not a web service\n' "$type" >&2; rc=2; continue ;;
        esac
        [[ "$addr" != *:* || "$addr" == \[* ]] || addr="[$addr]"
        command xdg-open "$scheme://$addr:$port" > /dev/null 2>&1 || rc=$?
      done
      ;;
    *)
      printf 'network: %s does not apply to %s\n' "$action" "$mode" >&2
      return 2
      ;;
  esac
  ((rc == 0)) || fzx::pause
  return "$rc"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  # shellcheck source=../../lib/core.sh
  declare -F fzx::require > /dev/null || source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" network
  network::action "$@"
}
