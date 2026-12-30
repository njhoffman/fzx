#!/usr/bin/env bash
# quick source: the rows of the list FZX_MODE names, from FZX_QUICK_SOURCE (config.sh); also the helpers the
# table, preview and actions share. Lines are the command's own output, as it prints them.

# quick::names: the lists, one name a line, in name order (FZX_QUICK's keys: a description makes a list)
quick::names() {
  ((${#FZX_QUICK[@]})) || return 0
  printf '%s\n' "${!FZX_QUICK[@]}" | LC_ALL=C sort
}

# quick::usable <name>: the list has a source and what it needs is installed
quick::usable() {
  local c
  [[ -n "${FZX_QUICK_SOURCE[$1]:-}" ]] || return 1
  for c in ${FZX_QUICK_NEEDS[$1]:-}; do command -v "$c" > /dev/null || return 1; done
}

# quick::fill <template> <row> <var>: the template with {} the whole row and {N} its Nth field (tab fields with
# FZX_QUICK_DELIM tab, else runs of blanks; {-N} counts from the end), each shell-quoted; a field past the
# row's end is empty ('')
quick::fill() {
  local _t="$1" _row="$2" _f=() _out="" _n _q
  if [[ "${FZX_QUICK_DELIM[${FZX_MODE:-}]:-}" == tab ]]; then
    IFS=$'\t' read -r -a _f <<< "$_row"
  else
    read -r -a _f <<< "$_row"
  fi
  local _pre _rest
  while [[ "$_t" == *"{"* ]]; do
    _pre="${_t%%"{"*}" _rest="${_t#*"{"}"
    # a brace that starts no placeholder ({print} in awk, ${x} in the shell): as it is
    if [[ ! "$_rest" =~ ^(-?[0-9]*)\}(.*)$ ]]; then
      _out+="$_pre{" _t="$_rest"
      continue
    fi
    _n="${BASH_REMATCH[1]}" _t="${BASH_REMATCH[2]}"
    if [[ -z "$_n" ]]; then
      printf -v _q '%q' "$_row"
    elif ((_n < 0 && -_n <= ${#_f[@]})); then
      printf -v _q '%q' "${_f[${#_f[@]} + _n]}"
    elif ((_n > 0 && _n <= ${#_f[@]})); then
      printf -v _q '%q' "${_f[_n - 1]}"
    else
      _q="''"
    fi
    _out+="$_pre$_q"
  done
  printf -v "$3" '%s' "$_out$_t"
}

# quick::source: the list's rows (FZX_MODE: its name)
quick::source() {
  local name="${FZX_MODE:-}"
  if [[ -z "$name" || -z "${FZX_QUICK[$name]+x}" ]]; then
    fzx::note_row 1 "no quick lists: FZX_QUICK in ~/.config/fzx/modules/quick/config.sh (fzx help quick)"
    return 0
  fi
  quick::usable "$name" || {
    printf 'quick: %s needs %s\n' "$name" "${FZX_QUICK_NEEDS[$name]:-a source command (FZX_QUICK_SOURCE)}" >&2
    return 1
  }
  bash -c "${FZX_QUICK_SOURCE[$name]}" < /dev/null
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" quick
  quick::source "$@"
}
