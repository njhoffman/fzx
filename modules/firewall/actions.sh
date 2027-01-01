#!/usr/bin/env bash
# firewall actions through sudo (in the foreground, so it can ask for the password); a failure stays on
# screen until a key

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# firewall::_as_root <args...>: ufw as root: directly when root, else through sudo (which may ask)
firewall::_as_root() {
  if ((EUID == 0)); then command ufw "$@"; else command sudo ufw "$@"; fi
}

# firewall::_profile_ports <profile>: the ports= value of an application profile (FZX_FIREWALL_APPS_DIR,
# default /etc/ufw/applications.d: readable without root, unlike ufw app info), e.g. "22/tcp" or "80,443/tcp|53"
firewall::_profile_ports() {
  local f
  for f in "${FZX_FIREWALL_APPS_DIR:-/etc/ufw/applications.d}"/*; do
    [[ -f "$f" && -r "$f" ]] || continue
    command awk -v want="$1" '
      /^\[/ { sec = substr($0, 2, length($0) - 2); next }
      sec == want && /^ports=/ { print substr($0, 7); found = 1; exit }
      END { exit !found }' "$f" && return 0
  done
  return 1
}

# firewall::_covers <ports> <port>: whether a profile's ports value (lists, ranges a:b, "|"-separated) has the port
firewall::_covers() {
  local part p a b
  local IFS='|'
  for part in $1; do
    part="${part%%/*}"
    IFS=','
    for p in $part; do
      if [[ "$p" == *:* ]]; then
        a="${p%%:*}" b="${p#*:}"
        [[ "$a" =~ ^[0-9]+$ && "$b" =~ ^[0-9]+$ ]] && (($2 >= a && $2 <= b)) && return 0
      elif [[ "$p" =~ ^[0-9]+$ ]] && (($2 == p)); then
        return 0
      fi
    done
    IFS='|'
  done
  return 1
}

# firewall::_ssh_port <var>: the port this ssh session came in on (SSH_CONNECTION's fourth field); fails outside one
firewall::_ssh_port() {
  local _sp=""
  [[ -n "${SSH_CONNECTION:-}" ]] && read -r _ _ _ _sp <<< "$SSH_CONNECTION"
  printf -v "$1" '%s' "$_sp"
  [[ "$_sp" =~ ^[0-9]+$ ]]
}

# firewall::_lets_in <rule as listed or added> <port>: it allows (or limits) what comes in on the port: by its number, or
# a profile's
firewall::_lets_in() {
  local rule="${1%% comment *}" w f name ports
  rule="${rule%%#*}"
  [[ "${rule,,}" == *allow* || "${rule,,}" == *limit* ]] && [[ " ${rule,,} " != *" out "* ]] || return 1
  for w in $rule; do
    [[ "$w" =~ ^[0-9][0-9:,]*(/(tcp|udp))?$ && "$w" != */udp ]] && firewall::_covers "$w" "$2" && return 0
  done
  for f in "${FZX_FIREWALL_APPS_DIR:-/etc/ufw/applications.d}"/*; do
    [[ -f "$f" && -r "$f" ]] || continue
    while IFS= read -r name; do
      [[ "$rule" == *"$name"* ]] && ports="$(firewall::_profile_ports "$name")" && firewall::_covers "$ports" "$2" && return 0
    done < <(command sed -n 's/^\[\(.*\)\]$/\1/p' "$f")
  done
  return 1
}

# firewall::_ssh_confirm <port> <what it does> <question>: say that the ssh session can be cut off, and ask again
firewall::_ssh_confirm() {
  local red=$'\e[1;31m' r=$'\e[0m'
  [[ -n "${NO_COLOR:+x}" ]] && red="" r=""
  fzx::require builtin
  printf '\n%swarning:%s %s port %s, which this ssh session uses: it can cut the session off\n' "$red" "$r" "$2" "$1" >> "${FZX_TTY:-/dev/tty}"
  fzx::confirm "$3"
}

# firewall::_deny_confirm <profiles...>: ask before denying them, warning when one covers the port this ssh
# session came in on (SSH_CONNECTION's fourth field)
firewall::_deny_confirm() {
  local id ports port="" warn=()
  if firewall::_ssh_port port; then
    for id; do
      ports="$(firewall::_profile_ports "$id")" || continue
      firewall::_covers "$ports" "$port" && warn+=("$id")
    done
  fi
  fzx::require builtin
  if ((${#warn[@]})); then
    local red=$'\e[1;31m' r=$'\e[0m'
    [[ -n "${NO_COLOR:+x}" ]] && red="" r=""
    printf '\n%swarning:%s %s covers port %s, which this ssh session uses: denying it can cut the session off\n' \
      "$red" "$r" "${warn[*]}" "$port" >> "${FZX_TTY:-/dev/tty}"
  fi
  fzx::confirm "deny the profiles" "$@"
}

# firewall::_words <spec> [keep]: FIREWALL_WORDS, a rule as `ufw show added` prints it, split into words as
# the shell would ('Postfix SMTPS' is one); a comment is left out (delete matches the rule without it)
# unless keep is given
firewall::_words() {
  declare -ga FIREWALL_WORDS
  local _s="$1" _w="" _q="" _c _i _have=0
  FIREWALL_WORDS=()
  [[ -n "${2:-}" ]] || _s="${_s%% comment *}"
  for ((_i = 0; _i < ${#_s}; _i++)); do
    _c="${_s:_i:1}"
    if [[ -n "$_q" ]]; then
      if [[ "$_c" == "$_q" ]]; then _q=""; else _w+="$_c"; fi
    elif [[ "$_c" == "'" || "$_c" == '"' ]]; then
      _q="$_c" _have=1
    elif [[ "$_c" == " " ]]; then
      ((_have)) && FIREWALL_WORDS+=("$_w")
      _w="" _have=0
    else
      _w+="$_c" _have=1
    fi
  done
  ((_have)) && FIREWALL_WORDS+=("$_w")
  return 0
}

# firewall::rule_history: where the typed rules are kept (newest last)
firewall::rule_history() { printf '%s/firewall/rule_history' "$FZX_STATE_DIR"; }

# firewall::_add <position|""> <rule>: check the rule with `ufw --dry-run`, then add it (at the position:
# `ufw insert N`). A rule starts with allow, deny, reject or limit, or with route and one of these (a forwarded one:
# `ufw route insert N ...`); a leading "ufw" is dropped
firewall::_add() {
  local pos="$1" rule="$2" out verb pre=()
  rule="${rule#"${rule%%[![:space:]]*}"}"
  rule="${rule#ufw }"
  firewall::_words "$rule" keep
  verb="${FIREWALL_WORDS[0]:-}"
  if [[ "$verb" == route ]]; then
    pre=(route) verb="${FIREWALL_WORDS[1]:-}"
    FIREWALL_WORDS=("${FIREWALL_WORDS[@]:1}")
  fi
  case "$verb" in
    allow | deny | reject | limit) ;;
    *)
      printf 'firewall: a rule starts with allow, deny, reject or limit (after route for a forwarded one): %s\n' "$rule" >&2
      return 2
      ;;
  esac
  [[ -n "$pos" ]] && pre+=(insert "$pos")
  if ! out="$(firewall::_as_root --dry-run "${pre[@]}" "${FIREWALL_WORDS[@]}" 2>&1)"; then
    printf '%s\n' "$out" >&2
    return 1
  fi
  firewall::_as_root "${pre[@]}" "${FIREWALL_WORDS[@]}"
}

# firewall::_ask_add <position|"">: read a rule on the terminal (readline, the history), then add it
firewall::_ask_add() {
  local rule prompt="ufw"
  fzx::require ask
  [[ -n "$1" ]] && prompt+=" insert $1"
  printf '\e[2me.g. allow 8080/tcp, allow from 192.168.1.0/24 to any port 22 proto tcp, deny out 25 comment '"'"'mail'"'"'\e[0m\n'
  fzx::ask "$(firewall::rule_history)" "$prompt" rule "${FZX_FIREWALL_RULE_HISTORY:-100}" || return 0
  firewall::_add "$1" "$rule"
}

# firewall::_unchanged: the rules numbered FIREWALL_IDS are still FIREWALL_TEXTS, as they were listed (rules are
# deleted by number, and another may have it by now). Ids given without their texts are taken as they are
firewall::_unchanged() {
  local i rows
  ((${#FIREWALL_TEXTS[@]})) || return 0
  # the list is read with sudo -n: an expired sudo asks here, or every rule would look changed
  if ((EUID != 0)) && ! command sudo -n true 2> /dev/null && ! command sudo -v; then
    printf 'firewall: the rules need root to be read\n' >&2
    return 1
  fi
  rows="$(FZX_SORT_HEADER=0 firewall::rules)"
  for i in "${!FIREWALL_IDS[@]}"; do
    [[ "${FIREWALL_IDS[i]}" =~ ^[0-9]+$ ]] || continue
    [[ "$(awk -F '\t' -v n="${FIREWALL_IDS[i]}" '$1 == n { print $2; exit }' <<< "$rows")" == "${FIREWALL_TEXTS[i]:-}" ]] && continue
    printf 'firewall: rule %s is no longer "%s": reload the list\n' "${FIREWALL_IDS[i]}" "${FIREWALL_TEXTS[i]:-}" >&2
    return 1
  done
}

# firewall::action <action> <id...> [-- <rule as listed...>]
firewall::action() {
  local action="${1:-}" mode="${FZX_MODE:-rules}" id rc=0 ids=() port="" rule
  shift
  FIREWALL_IDS=() FIREWALL_TEXTS=()
  while (($#)) && [[ "$1" != -- ]]; do FIREWALL_IDS+=("$1") && shift; done
  (($#)) && shift && FIREWALL_TEXTS=("$@")
  set -- "${FIREWALL_IDS[@]}"
  for id; do [[ -n "$id" && "$id" != - ]] && ids+=("$id"); done
  case "$action:$mode" in
    delete:rules)
      firewall::_unchanged || { fzx::pause; return 1; }
      if firewall::_ssh_port port; then
        for id in "${!FIREWALL_IDS[@]}"; do
          rule="${FIREWALL_TEXTS[id]:-}"
          [[ "${FIREWALL_IDS[id]}" == added:* ]] && rule="${FIREWALL_IDS[id]#added:}"
          firewall::_lets_in "$rule" "$port" || continue
          firewall::_ssh_confirm "$port" "\"$rule\" lets in" "delete it anyway" || return 0
          break
        done
      fi
      # rules added while ufw is off go by the rule itself; numbers shift down after a delete: the
      # highest first
      for id in "${ids[@]}"; do
        [[ "$id" == added:* ]] || continue
        firewall::_words "${id#added:}"
        if [[ "${FIREWALL_WORDS[0]:-}" == route ]]; then
          firewall::_as_root route delete "${FIREWALL_WORDS[@]:1}" || rc=$?
        else
          firewall::_as_root delete "${FIREWALL_WORDS[@]}" || rc=$?
        fi
      done
      mapfile -t ids < <(printf '%s\n' "${ids[@]}" | grep -E '^[0-9]+$' | sort -rn)
      for id in "${ids[@]}"; do firewall::_as_root --force delete "$id" || rc=$?; done
      ;;
    allow:apps | deny:apps)
      # deny turns an allow of the profile in place: asked first, warned when it covers this ssh session's port
      if [[ "$action" == deny ]] && ! firewall::_deny_confirm "${ids[@]}"; then
        return 0
      fi
      for id in "${ids[@]}"; do firewall::_as_root "$action" "$id" || rc=$?; done
      ;;
    add:*) firewall::_ask_add "" || rc=$? ;;
    insert:rules)
      # above the first selected rule; rules added while ufw is off have no number to insert at
      id="$(printf '%s\n' "${ids[@]}" | grep -m1 -E '^[0-9]+$')" || id=""
      if [[ -z "$id" ]]; then
        printf 'firewall: insert goes above a numbered rule (ufw on): focus one\n' >&2
        rc=2
      elif ! firewall::_unchanged; then
        rc=1
      else
        firewall::_ask_add "$id" || rc=$?
      fi
      ;;
    enable:*)
      # --force leaves out ufw's own warning
      if firewall::_ssh_port port; then
        while IFS= read -r rule; do
          firewall::_lets_in "$rule" "$port" && port="" && break
        done < <(firewall::_as_root show added 2> /dev/null)
        [[ -z "$port" ]] || firewall::_ssh_confirm "$port" "no rule lets in" "turn ufw on anyway" || return 0
      fi
      firewall::_as_root --force enable || rc=$?
      ;;
    disable:*) firewall::_as_root disable || rc=$? ;;
    delete:* | allow:* | deny:* | insert:*)
      printf 'firewall: %s does not apply to %s\n' "$action" "$mode" >&2
      return 2
      ;;
    *)
      printf 'firewall: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac
  ((rc)) && fzx::pause
  return "$rc"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" firewall
  firewall::action "$@"
}
