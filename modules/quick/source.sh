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

# quick::fill <template> <row> <var>: the template made into a command that takes the row's fields as its
# arguments (quick::exec runs it): {N} becomes a reference to the Nth field ({-N} counts from the end), {} to
# the whole row, written for where it stands (outside quotes "${N}", inside "..." ${N}, inside '...' '"${N}"'),
# so nothing in a row is ever evaluated. \{ is a literal brace ([0-9]\{2} for a regex's {2}). Fields are tab-
# separated with FZX_QUICK_DELIM tab, else runs of blanks; the fields go into _QUICK_ARGS
quick::fill() {
  local _t="$1" _row="$2" _f=() _out="" _n _ref _pre _rest _c _i _st=0
  if [[ "${FZX_QUICK_DELIM[${FZX_MODE:-none}]:-}" == tab ]]; then
    # not read: it takes tabs in a row as one, and an empty field would be gone
    mapfile -d $'\t' -t _f < <(printf '%s\t' "$_row")
  else
    read -r -a _f <<< "$_row"
  fi
  _QUICK_ARGS=("${_f[@]}")
  _QUICK_ROW="$_row"
  while [[ "$_t" == *"{"* ]]; do
    _pre="${_t%%"{"*}" _rest="${_t#*"{"}"
    # the quoting the text before the brace leaves open: 0 none, 1 '...', 2 "..."
    for ((_i = 0; _i < ${#_pre}; _i++)); do
      _c="${_pre:_i:1}"
      case "$_st$_c" in
        "0'") _st=1 ;;
        "1'") _st=0 ;;
        '0"') _st=2 ;;
        '2"') _st=0 ;;
        0\\ | 2\\) ((_i + 1 < ${#_pre})) && ((_i++)) ;;
      esac
    done
    # an escaped brace, or one that starts no placeholder ({print} in awk, ${x} in the shell): as it is
    if [[ "$_pre" == *\\ && "$_st" != 1 ]]; then
      _out+="${_pre%\\}{" _t="$_rest"
      continue
    fi
    if [[ ! "$_rest" =~ ^(-?[0-9]*)\}(.*)$ ]]; then
      _out+="$_pre{" _t="$_rest"
      continue
    fi
    _n="${BASH_REMATCH[1]}" _t="${BASH_REMATCH[2]}"
    if [[ -z "$_n" ]]; then
      _ref='FZX_QUICK_ROW'
    elif ((_n < 0 && -_n <= ${#_f[@]})); then
      _ref=$((${#_f[@]} + _n + 1))
    elif ((_n > 0)); then
      _ref="$_n"
    else
      # {0}, or {-N} past the start: empty
      _ref='FZX_QUICK_NONE'
    fi
    case "$_st" in
      0) _out+="$_pre\"\${$_ref}\"" ;;
      2) _out+="$_pre\${$_ref}" ;;
      1) _out+="$_pre'\"\${$_ref}\"'" ;;
    esac
  done
  printf -v "$3" '%s' "$_out$_t"
}

# quick::exec <command> [bash args...]: a command quick::fill made, with the fields it read as arguments
quick::exec() {
  local cmd="$1"
  shift
  FZX_QUICK_ROW="$_QUICK_ROW" FZX_QUICK_NONE="" bash "$@" -c "$cmd" quick "${_QUICK_ARGS[@]}"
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
