#!/usr/bin/env bash
# man preview: the page rendered at the preview's width (lib/render.sh: bat when installed), or the tldr page

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"
# shellcheck source=../../lib/render.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/render.sh"

# man::split <id> <name var> <section var>: "name(section)" apart; a bare name has no section
man::split() {
  local _id="$1"
  if [[ "$_id" =~ ^(.+)\(([^\(\)]+)\)$ ]]; then
    printf -v "$2" '%s' "${BASH_REMATCH[1]}"
    printf -v "$3" '%s' "${BASH_REMATCH[2]}"
  else
    printf -v "$2" '%s' "$_id"
    printf -v "$3" ''
  fi
}

# man::page <id>: the page as plain text, MANWIDTH wide
man::page() {
  local name sec
  man::split "$1" name sec
  command man ${sec:+"$sec"} -- "$name" 2> /dev/null | command col -bx
}

# man::zsh_entry <page:name>: the entry's text out of the zsh manual page, MANWIDTH wide: from the line at
# man's 7-column indent whose first word is the name (in the sections the index reads, as man::zsh_index
# finds it) to the next such line once the entry's own text has started
man::zsh_entry() {
  local page="${1%%:*}" name="${1#*:}"
  command man "$page" 2> /dev/null | command col -bx | awk -v name="$name" '
    function inline(l) { return length(l) > 14 && substr(l, 15, 1) != " " && substr(l, 8, 7) ~ /^[^ ]+ +$/ }
    /^[A-Z][A-Z0-9 ()-]+$/ { if (on) exit; sect = $0; cand = ""; next }
    sect !~ /^(DESCRIPTION OF OPTIONS|SHELL BUILTIN COMMANDS|PARAMETERS (SET|USED) BY THE SHELL|STANDARD WIDGETS|ZLE BUILTINS)$/ { next }
    on {
      if ($0 ~ /^       [^ ]/ && body) exit
      print
      if ($0 ~ /^              [^ ]/) body = 1
      next
    }
    # a line naming the entry is taken once its text follows (a wrapped sentence that starts with the
    # name is not); a short tag with its text on the same line at once
    /^       [^ ]/ {
      if ($1 == name && inline($0)) { print; on = 1; body = 1; next }
      if ($1 == name && cand == "") { cand = $0; next }
      if (cand != "") cand = cand "\n" $0
      next
    }
    { ind = match($0, /[^ ]/) - 1 }
    ind > 7 && ind < 14 && cand != "" { cand = cand "\n" $0; next }
    /^              [^ ]/ && cand != "" { print cand; print; on = 1; body = 1; next }
    { cand = "" }'
}

# man::view <var>: what the preview shows: man, tldr or cheat (alt-v); tldr mode starts with its own
man::view() {
  local _v=""
  [[ -n "${FZX_SESSION_DIR:-}" ]] && declare -F fzx::state_get > /dev/null && { fzx::state_get man_view _v 2> /dev/null || _v=""; }
  [[ -n "$_v" ]] || { _v="man"; [[ "${FZX_MODE:-}" == tldr ]] && _v=tldr; }
  printf -v "$1" '%s' "$_v"
}

# man::cheat <name>: the cheat sheet from FZX_MAN_CHEAT_URL, kept for FZX_MAN_CHEAT_TTL; an old one when it cannot be
# reached
man::cheat() {
  local enc file tmp
  # everything but letters, digits and -_. is percent-encoded: the path holds one name, whatever is in it
  enc="$(printf '%s' "$1" | od -An -v -tx1 | tr -d ' \n' | awk '{
    for (i = 1; i < length($0); i += 2) { h = substr($0, i, 2); out = out "%" toupper(h) } print out }')"
  [[ "$1" =~ ^[A-Za-z0-9_][A-Za-z0-9._-]*$ ]] && enc="$1"
  file="${FZX_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/fzx}/man/cheat/$enc"
  if ! fzx::file_fresh "$file" "${FZX_MAN_CHEAT_TTL:-1d}"; then
    # the cursor may only be passing: fzf kills this when it moves on
    sleep 0.3
    tmp="$file.$BASHPID"
    mkdir -p -- "${file%/*}"
    if command curl -fsSL --max-time 8 -A curl -- "${FZX_MAN_CHEAT_URL%/}/$enc?T" > "$tmp" 2> /dev/null && [[ -s "$tmp" ]]; then
      mv -f -- "$tmp" "$file"
    else
      rm -f -- "$tmp"
      [[ -f "$file" ]] || { printf 'no cheat sheet: %s (%s)\n' "$1" "${FZX_MAN_CHEAT_URL:-off}"; return 0; }
    fi
  fi
  # shellcheck disable=SC2119  # no field: the whole line
  command cat -- "$file" | fzx::glyphs_plain | fzx::render_text --language bash --style plain --wrap
}

# man::at_match <query>: the page on stdin from just above the first line the query matches, that line marked; the
# whole page when none does (man -K reads the source, where a line breaks elsewhere)
man::at_match() {
  local text n=""
  text="$(command cat)"
  [[ -n "$1" ]] && n="$(grep -n -i -m1 -E -e "$1" <<< "$text" 2> /dev/null | cut -d: -f1)"
  if [[ -z "$n" ]]; then
    fzx::render_text --language man --style plain <<< "$text"
    return
  fi
  local from=$((n > 4 ? n - 4 : 1))
  local dim=$'\e[38;5;244m' rst=$'\e[0m'
  [[ -n "${NO_COLOR:+x}" ]] && dim="" rst=""
  printf '%sline %s, the first match%s\n' "$dim" "$n" "$rst"
  tail -n "+$from" <<< "$text" | fzx::render_text --language man --style plain --mark "$((n - from + 1))"
}

# man::preview <id>
man::preview() {
  local id="${1:-}" cols="${FZF_PREVIEW_COLUMNS:-80}" view name sec
  [[ -n "$id" ]] || return 0
  if [[ "${FZX_MODE:-commands}" != zsh ]]; then
    # (under the callback core is there, but not always the session)
    [[ -z "${FZX_SESSION_DIR:-}" ]] || ! declare -F fzx::require > /dev/null || fzx::require session
    man::view view
    man::split "$id" name sec
  fi
  if [[ "${view:-}" == cheat ]]; then
    man::cheat "$name"
    return 0
  fi
  if [[ "${view:-}" == tldr ]]; then
    id="$name"
    command tldr --color always -- "$id" 2> /dev/null || printf 'no tldr page: %s\n' "$id"
    return 0
  fi
  if [[ "${FZX_MODE:-commands}" == zsh ]]; then
    # the entry's 7 columns of indent go: the text keeps the preview's width
    MANWIDTH="$((cols + 7))" man::zsh_entry "$id" | sed -e 's/^       //' | fzx::render_text --language man --style plain
    return 0
  fi
  if [[ "${FZX_MODE:-commands}" == content ]]; then
    MANWIDTH="$cols" man::page "$id" | man::at_match "${FZF_QUERY:-}"
    return 0
  fi
  MANWIDTH="$cols" man::page "$id" | fzx::render_text --language man --style plain
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config session
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" man
  man::preview "$@"
}
