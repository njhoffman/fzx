#!/usr/bin/env bash
# network preview by mode: ports and connections the process (user, start, command line) and its sockets;
# interfaces their addresses and counters (ip -s) and NetworkManager's view; routes the route in detail and
# its interface; wifi the network in detail and whether a connection is saved for it; services the
# service's address and TXT records; files the file (stat).

[[ -n "${_FZX_CORE_LOADED:-}" ]] || source "${FZX_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}/lib/core.sh"

# network::preview <id>
# network::_pairs <array>: "label<TAB>value" lines from stdin onto the array as label value pairs
network::_pairs() {
  local -n _p="$1"
  local _k _v
  while IFS=$'\t' read -r _k _v; do _p+=("$_k" "$_v"); done
}

# network::_pv <array>: the pairs drawn: title and note (when there) as the title, the rest as labels and values
network::_pv() {
  local -n _a="$1"
  local _i _title="" _note="" _rest=()
  for ((_i = 0; _i + 1 < ${#_a[@]}; _i += 2)); do
    case "${_a[_i]}" in
      title) _title="${_a[_i + 1]}" ;;
      note) _note="${_a[_i + 1]}" ;;
      *) _rest+=("${_a[_i]}" "${_a[_i + 1]}") ;;
    esac
  done
  [[ -n "$_title" ]] && fzx::pv_title "$_title" "$_note"
  ((${#_rest[@]})) && fzx::pv_kv "${_rest[@]}"
  return 0
}

network::preview() {
  local id="${1:-}" b=$'\e[1m' d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m'
  [[ -n "${NO_COLOR:+x}" ]] && b="" d="" r=""
  case "${FZX_MODE:-ports}" in
    ports | connections)
      local pid="${id%%/*}" proto port rest
      # (a shared port: its first process, the others named)
      [[ "$pid" == *,* ]] && printf 'shared by processes %s\n\n' "${pid//,/, }"
      pid="${pid%%,*}"
      rest="${id#*/}" proto="${rest%%/*}" port="${rest#*/}"
      if [[ ! "$pid" =~ ^[0-9]+$ ]]; then
        printf '%s/%s: the process is not yours; turn on root (sudo -n) to see it\n' "$port" "$proto"
        return 0
      fi
      [[ -d "/proc/$pid" ]] || { printf 'process %s has exited\n' "$pid"; return 0; }
      command ps -o pid=,user=,lstart=,etime= -p "$pid" | awk -v b="$b" -v r="$r" '{ printf "%s%s%s  %s  started %s %s %s %s %s (%s ago)\n", b, $1, r, $2, $3, $4, $5, $6, $7, $8 }'
      tr '\0' ' ' < "/proc/$pid/cmdline" 2> /dev/null
      printf '\n\n%ssockets%s\n' "$b" "$r"
      command lsof -n -P -w -a -i -p "$pid" 2> /dev/null | awk 'NR > 1 { $1 = $2 = $3 = $4 = $6 = $7 = ""; sub(/^ +/, ""); print "  " $0 }'
      ;;
    interfaces)
      local kv=()
      fzx::require pv
      network::_pairs kv < <(command ip -j -s addr show dev "$id" 2> /dev/null | command jq -r '.[0] // empty |
        def size: if . >= 1073741824 then "\(. * 10 / 1073741824 | floor / 10) GiB" elif . >= 1048576 then
          "\(. * 10 / 1048576 | floor / 10) MiB" elif . >= 1024 then "\(. / 1024 | floor) KiB" else "\(.) B" end;
        "title\t\(.ifname)", "note\t\(.operstate | ascii_downcase)  mtu \(.mtu)",
        "mac\t\(.address // "")",
        "ipv4\t\([.addr_info[] | select(.family == "inet") | "\(.local)/\(.prefixlen)"] | join(" "))",
        "ipv6\t\([.addr_info[] | select(.family == "inet6") | "\(.local)/\(.prefixlen)"] | join(" "))",
        (.stats64 // {} | "received\t\(.rx.bytes // 0 | size), \(.rx.packets // 0) packets\(if (.rx.errors // 0) > 0 then ", \(.rx.errors) errors" else "" end)",
          "sent\t\(.tx.bytes // 0 | size), \(.tx.packets // 0) packets\(if (.tx.errors // 0) > 0 then ", \(.tx.errors) errors" else "" end)")')
      if ((!${#kv[@]})); then
        command ip -s addr show dev "$id" 2> /dev/null
        return 0
      fi
      if command -v nmcli > /dev/null; then
        # NetworkManager's view: type, connection, state, gateways and DNS (several values joined)
        network::_pairs kv < <(command nmcli -t -f GENERAL.TYPE,GENERAL.CONNECTION,GENERAL.STATE,IP4.GATEWAY,IP4.DNS,IP6.GATEWAY \
          device show "$id" 2> /dev/null | awk -F: '
            { k = tolower($1); sub(/^general\./, "", k); sub(/\[[0-9]+\]$/, "", k); sub(/^ip4\./, "", k); sub(/^ip6\.gateway/, "gateway6", k)
              v = substr($0, length($1) + 2); if (v == "" || v == "--") next
              if (k in val) val[k] = val[k] " " v; else { val[k] = v; order[++n] = k } }
            END { for (i = 1; i <= n; i++) printf "%s\t%s\n", order[i], val[order[i]] }')
      fi
      network::_pv kv
      ;;
    routes)
      local kv=() dev=""
      [[ "$id" == *" dev "* ]] && dev="${id##* dev }"
      fzx::require pv
      # shellcheck disable=SC2086  # the id is "DEST dev DEV", words ip takes as they are
      network::_pairs kv < <({ command ip -j -d route show $id 2> /dev/null || command ip -j -6 -d route show $id 2> /dev/null; } |
        command jq -r --arg dev "$dev" '.[0] // empty | "title\t\(.dst)", "note\t\(.type // "")",
          "gateway\t\(.gateway // "")", "device\t\(.dev // $dev)", "source\t\(.prefsrc // "")", "protocol\t\(.protocol // "")",
          "scope\t\(.scope // "")", "metric\t\(.metric // "" | tostring)", "table\t\(.table // "")",
          "flags\t\((.flags // []) | join(" "))"')
      if ((!${#kv[@]})); then
        # shellcheck disable=SC2086
        command ip -d route show $id 2> /dev/null || command ip -6 -d route show $id
        return 0
      fi
      [[ -n "$dev" ]] && kv+=(addresses "$(command ip -br addr show dev "$dev" 2> /dev/null | awk '{ $1 = $2 = ""; sub(/^ +/, ""); print }')")
      network::_pv kv
      ;;
    wifi)
      local kv=() ssid
      fzx::require pv
      # -t: "FIELD:value" lines, the colons in a value escaped
      network::_pairs kv < <(command nmcli -t -m multiline -f SSID,BSSID,MODE,CHAN,FREQ,RATE,SIGNAL,BARS,SECURITY,WPA-FLAGS,RSN-FLAGS \
        device wifi list bssid "$id" --rescan no 2> /dev/null | awk '
          { i = index($0, ":"); k = tolower(substr($0, 1, i - 1)); v = substr($0, i + 1); gsub(/\\:/, ":", v)
            if (k == "ssid") { printf "title\t%s\n", (v == "" ? "(hidden)" : v); next }
            if (k == "bssid") { printf "note\t%s\n", v; next }
            if (v != "" && v != "--" && !seen[k]++) printf "%s\t%s\n", k, v }')
      ssid="$(command nmcli -e no -g SSID device wifi list bssid "$id" --rescan no 2> /dev/null | head -1)"
      if [[ -n "$ssid" ]] && grep -qxF -- "$ssid" <<< "$(command nmcli -e no -g NAME connection show 2> /dev/null)"; then
        kv+=(saved "yes: alt-c connects without asking")
      else
        kv+=(saved "no: alt-c asks for the password")
      fi
      network::_pv kv
      ;;
    services)
      local type host addr port file
      IFS='|' read -r type host addr port <<< "$id"
      printf '%s%s%s  %s\n%s:%s  (%s)\n' "$b" "$host" "$r" "$type" "$addr" "$port" "$host:$port"
      fzx::require log session
      file="$FZX_CACHE_DIR/network/services"
      [[ -f "$file" ]] && awk -F'\t' -v t="$type" -v h="$host" -v a="$addr" -v d="$d" -v r="$r" '
        $2 == t && $3 == h && $4 == a {
          printf "\n%sname%s %s\n", d, r, $1
          n = split($6, f, "\" \""); if (n) printf "\n%sTXT records%s\n", d, r
          for (i = 1; i <= n; i++) { gsub(/^"|"$/, "", f[i]); if (f[i] != "") print "  " f[i] }
        }' "$file"
      ;;
    files)
      [[ -e "$id" ]] && command stat -- "$id" 2> /dev/null || printf '%s\n' "$id"
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  # shellcheck source=../../lib/core.sh
  declare -F fzx::require > /dev/null || source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" network
  network::preview "$@"
}
