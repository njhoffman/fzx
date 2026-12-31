#!/usr/bin/env bash
# fzftab actions on the working copy (remove, up, down, clear2, revert) and save, which writes it to the colors
# file; the transforms behind enter (edit: the value picker, colors:pick, for a color; the values list,
# fzftab:values, for a setting), alt-e (edit2: the picker for the second color), alt-N (new: a pattern from the
# query, or a cycle color) and the values list's enter (value: the setting's new value, back to the list)

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# fzftab::_load: the working copy into FZFTAB_K/A/B (made from the file first), its path in FZFTAB_WORK
fzftab::_load() {
  fzftab::work_file FZFTAB_WORK || { printf 'fzftab: no session to edit in\n' >&2; return 1; }
  fzftab::work > /dev/null
  fzftab::_read "$FZFTAB_WORK"
}

# fzftab::_index <id> <var>: the row's index in FZFTAB_K/A/B (-1 for none)
fzftab::_index() {
  local _i _n=0
  printf -v "$2" '%s' -1
  for ((_i = 0; _i < ${#FZFTAB_K[@]}; _i++)); do
    case "$1" in
      map:*) [[ "${FZFTAB_K[_i]}" == map && "${FZFTAB_A[_i]}" == "${1#map:}" ]] && { printf -v "$2" '%s' "$_i"; return 0; } ;;
      cycle:*) [[ "${FZFTAB_K[_i]}" == cycle ]] && ((++_n == ${1#cycle:})) && { printf -v "$2" '%s' "$_i"; return 0; } ;;
      color:* | set:*) [[ "${FZFTAB_K[_i]}" == "${1%%:*}" && "${FZFTAB_A[_i]}" == "${1#*:}" ]] && { printf -v "$2" '%s' "$_i"; return 0; } ;;
    esac
  done
  return 1
}

# fzftab::remove <id...>: the rows out of the working copy
fzftab::remove() {
  local id i
  local -a drop=() k=() a=() b=() c=()
  fzftab::_load || return 1
  for id; do fzftab::_index "$id" i && drop+=("$i"); done
  for ((i = 0; i < ${#FZFTAB_K[@]}; i++)); do
    [[ " ${drop[*]} " == *" $i "* ]] && continue
    k+=("${FZFTAB_K[i]}") a+=("${FZFTAB_A[i]}") b+=("${FZFTAB_B[i]}") c+=("${FZFTAB_C[i]}")
  done
  FZFTAB_K=("${k[@]}") FZFTAB_A=("${a[@]}") FZFTAB_B=("${b[@]}") FZFTAB_C=("${c[@]}")
  fzftab::_write "$FZFTAB_WORK"
}

# fzftab::clear2 <id...>: the second color off these map and cycle rows
fzftab::clear2() {
  local id
  fzftab::_load || return 1
  for id; do
    case "$id" in
      map:*) fzftab::_set "map2:${id#map:}" "" ;;
      cycle:*) fzftab::_set "cycle2:${id#cycle:}" "" ;;
    esac
  done
  fzftab::_write "$FZFTAB_WORK"
}

# fzftab::move <-1|1> <id>: the row one place up or down among its kind
fzftab::move() {
  local step="$1" id="$2" i j t
  fzftab::_load || return 1
  fzftab::_index "$id" i || return 0
  for ((j = i + step; j >= 0 && j < ${#FZFTAB_K[@]}; j += step)); do
    [[ "${FZFTAB_K[j]}" == "${FZFTAB_K[i]}" ]] && break
  done
  ((j >= 0 && j < ${#FZFTAB_K[@]})) || return 0
  t="${FZFTAB_A[i]}" FZFTAB_A[i]="${FZFTAB_A[j]}" FZFTAB_A[j]="$t"
  t="${FZFTAB_B[i]}" FZFTAB_B[i]="${FZFTAB_B[j]}" FZFTAB_B[j]="$t"
  t="${FZFTAB_C[i]}" FZFTAB_C[i]="${FZFTAB_C[j]}" FZFTAB_C[j]="$t"
  fzftab::_write "$FZFTAB_WORK"
}

# fzftab::revert: drop the working copy and the picker's values (the next load starts from the file)
fzftab::revert() {
  fzftab::work_file FZFTAB_WORK || return 0
  rm -f -- "$FZFTAB_WORK" "$FZX_SESSION_DIR/state/theme_pending"
}

# fzftab::_set_names: the names of the set rows on stdin, sorted
fzftab::_set_names() { awk -F'\t' '$1 == "set" { print $2 }' | LC_ALL=C sort -u; }

# fzftab::save: the working copy into the colors file, under the file's leading comment lines; open shells
# read it at their next prompt (fzf-tab.zsh checks the file's time)
fzftab::save() {
  local file="${FZX_FZFTAB_COLORS_FILE:-}" head="" rows gone
  [[ -n "$file" ]] || { printf 'fzftab: FZX_FZFTAB_COLORS_FILE is not set\n' >&2; return 1; }
  fzftab::_load || return 1
  rows="$(cat "$FZFTAB_WORK")"
  if [[ "$rows" == "$(fzftab::saved)" ]]; then
    printf 'fzftab: nothing to save\n' >&2
    return 1
  fi
  [[ -r "$file" ]] && head="$(awk '/^#/ { print; next } { exit }' "$file")"
  mkdir -p -- "$(dirname -- "$file")"
  gone="$(LC_ALL=C comm -23 <(fzftab::_set_names < <(fzftab::saved)) <(fzftab::_set_names <<< "$rows"))"
  local tmp
  fzx::mktemp tmp || return 1
  if ! { printf '%s%s%s\n' "$head" "${head:+$'\n'}" "$rows" > "$tmp" && mv -f -- "$tmp" "$file"; }; then
    rm -f -- "$tmp"
    return 1
  fi
  # the zstyle dump holds a removed row's value until a shell writes it again (fzftab::live)
  if [[ -n "$gone" && -n "${FZX_STATE_DIR:-}" ]]; then
    mkdir -p -- "$FZX_STATE_DIR/fzftab" && printf '%s\n' "$gone" > "$FZX_STATE_DIR/fzftab/unset"
  fi
  fzftab::revert
  printf 'fzftab: saved %s\n' "$file"
}

# fzftab::action <remove|up|down|clear2|revert|save> <ids...>
fzftab::action() {
  local action="${1:-}"
  shift
  case "$action" in
    remove) fzftab::remove "$@" ;;
    up) fzftab::move -1 "${1:-}" ;;
    down) fzftab::move 1 "${1:-}" ;;
    clear2) fzftab::clear2 "$@" ;;
    revert) fzftab::revert ;;
    save) fzftab::save ;;
    *)
      printf 'fzftab: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac
}

# fzftab::_pick <id> <style> <sgr>: open colors:pick for the row, a child session whose enter sends the value
# here (state/theme_pending); its attribute toggles from the style, its query empty
fzftab::_pick() {
  local id="$1" style="$2" sgr="$3" act child w on=()
  fzx::require nav
  # this list's query stays out of the picker and out of the list when it comes back
  act="$(FZF_QUERY="" fzx::nav goto colors:pick --key "$id" --value "${style:-$sgr}")" || return
  if [[ "$act" =~ --resume\ ([^ ]+) && -d "$FZX_SESSIONS_DIR/${BASH_REMATCH[1]}" ]]; then
    child="$FZX_SESSIONS_DIR/${BASH_REMATCH[1]}"
    for w in ${style//,/ }; do
      case "${w,,}" in bold | dim | italic | underline | reverse) on+=("${w,,}") ;; esac
    done
    fzx::_kv_set "$child/state/toggles" "${on[*]}"
    fzx::_kv_set "$child/state/query" ""
    fzx::_kv_set "$child/state/pos" 1
  fi
  printf '%s' "$act"
}

# fzftab::_values <set:NAME> <value>: open the values list for the setting, a child session whose enter sends
# the value here (state/theme_pending)
fzftab::_values() {
  fzx::require nav
  FZF_QUERY="" fzx::nav goto fzftab:values --key "$1" --value "$2"
}

# fzftab::_value_pick <ids...>: the values list's enter: the query when typed, else the marked values (or the
# focused one) joined with spaces; written to the parent's pending edits, then back to the settings
fzftab::_value_pick() {
  local key="" value="" parent="" i id
  local -a vals=()
  fzx::session_args
  for ((i = 0; i < ${#FZX_ARGS[@]}; i++)); do [[ "${FZX_ARGS[i]}" == --key ]] && key="${FZX_ARGS[i + 1]:-}"; done
  fzx::_kv_get "$FZX_SESSION_DIR/meta/parent" parent 2> /dev/null || :
  [[ "$key" == set:* && -n "$parent" && -d "$FZX_SESSIONS_DIR/$parent" ]] || { printf 'bell'; return 0; }
  if [[ -n "${FZF_QUERY:-}" ]]; then
    value="$FZF_QUERY"
  else
    for id; do [[ "$id" == value:* ]] && vals+=("${id#value:}"); done
    value="${vals[*]}"
  fi
  [[ -n "$value" ]] || { printf 'bell'; return 0; }
  printf '%s\t%s\n' "$key" "$value" >> "$FZX_SESSIONS_DIR/$parent/state/theme_pending"
  # the list reads its rows again when it comes back
  fzx::_kv_set "$FZX_SESSIONS_DIR/$parent/state/fresh" 1
  fzx::require nav
  fzx::nav back
}

# fzftab::transform <edit ID STYLE SGR | edit2 ID STYLE2 SGR2 | new | value IDS...>
#   edit   enter: the picker for a map, cycle, color or seen row (a seen name gets a pattern of its own); the
#          values list for a setting
#   edit2  alt-e: the picker for a map or cycle row's second color
#   new    alt-N in colors: a group pattern from the query (an existing one is edited); without one, one more cycle color
#   value  the values list's enter: the setting's new value
fzftab::transform() {
  local act
  case "${1:-}" in
    edit)
      case "${2:-}" in
        map:* | cycle:* | seen:* | color:*) fzftab::_pick "${2:-}" "${3:-}" "${4:-}" ;;
        set:*) fzftab::_values "${2:-}" "${3:-}" ;;
        *) printf 'bell' ;;
      esac
      ;;
    edit2)
      case "${2:-}" in
        map:*) fzftab::_pick "map2:${2#map:}" "${3:-}" "${4:-}" ;;
        cycle:*) fzftab::_pick "cycle2:${2#cycle:}" "${3:-}" "${4:-}" ;;
        *) printf 'bell' ;;
      esac
      ;;
    value)
      shift
      fzftab::_value_pick "$@"
      ;;
    new)
      case "${FZX_MODE:-colors}" in
        colors) if [[ -n "${FZF_QUERY:-}" ]]; then fzftab::_pick "map:$FZF_QUERY" "" ""; else fzftab::_pick cycle:new "" ""; fi ;;
        *) printf 'bell' ;;
      esac
      ;;
    *)
      printf 'fzftab: unknown transform: %s\n' "${1:-}" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$FZFTAB_DIR" fzftab
  fzftab::action "$@"
}
