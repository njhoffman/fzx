#!/usr/bin/env bash
# snippets source (lib/snippets.sh keeps them): "id<TAB>display", by name: the name, the text's first line, its line count

# snippets::_line <file> <var>: the file's first line (shown as text: control characters dropped), with a
# mark when more follow (trailing blank lines not counted). No fork: this runs once per row.
snippets::_line() {
  local _sl_first="" _sl_n
  local -a _sl_lines=()
  mapfile -t _sl_lines < "$1"
  _sl_n=${#_sl_lines[@]}
  while ((_sl_n > 1)) && [[ -z "${_sl_lines[_sl_n - 1]//[[:space:]]/}" ]]; do ((_sl_n--)); done
  ((_sl_n)) && _sl_first="${_sl_lines[0]//[[:cntrl:]]/}"
  if ((_sl_n == 2)); then
    _sl_first+="  (+1 line)"
  elif ((_sl_n > 2)); then
    _sl_first+="  (+$((_sl_n - 1)) lines)"
  fi
  printf -v "$2" '%s' "$_sl_first"
}

# snippets::source
snippets::source() {
  local dir d name line note nk n=$'\e['"${FZX_COLORS[snippets_name]:-38;5;111}m" r=$'\e[0m'
  [[ -n "${NO_COLOR:+x}" ]] && n="" r=""
  fzx::require snippets keys
  fzx::snippets_dir dir
  fzx::action_hint action new nk alt-N
  note="no snippets yet: $nk adds one"
  [[ -d "$dir/saved" ]] || { fzx::note_row 1 "$note"; return 0; }
  for d in "$dir/saved"/*/; do
    d="${d%/}"
    [[ -f "$d/name" && -f "$d/value" ]] || continue
    name="$(< "$d/name")"
    snippets::_line "$d/value" line
    printf '%s\t%s\t%s%-24s%s %s\n' "${d##*/}" "$name" "$n" "${name//[[:cntrl:]]/}" "$r" "$line"
  done | LC_ALL=C sort -t$'\t' -k2,2 | cut -f1,3 | fzx::or_note 1 "$note"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" snippets
  snippets::source "$@"
}
