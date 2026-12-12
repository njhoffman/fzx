#!/usr/bin/env bash
# fzftab actions on the working copy (remove, up, down, revert) and save, which writes it to the colors file;
# the transforms behind enter (edit: the value picker, colors:pick, for the row) and alt-n (new: a pattern
# from the query, or a cycle color)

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
    esac
  done
  return 1
}

# fzftab::remove <id...>: the rows out of the working copy
fzftab::remove() {
  local id i
  local -a drop=() k=() a=() b=()
  fzftab::_load || return 1
  for id; do fzftab::_index "$id" i && drop+=("$i"); done
  for ((i = 0; i < ${#FZFTAB_K[@]}; i++)); do
    [[ " ${drop[*]} " == *" $i "* ]] && continue
    k+=("${FZFTAB_K[i]}") a+=("${FZFTAB_A[i]}") b+=("${FZFTAB_B[i]}")
  done
  FZFTAB_K=("${k[@]}") FZFTAB_A=("${a[@]}") FZFTAB_B=("${b[@]}")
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
  fzftab::_write "$FZFTAB_WORK"
}

# fzftab::revert: drop the working copy and the picker's values (the next load starts from the file)
fzftab::revert() {
  fzftab::work_file FZFTAB_WORK || return 0
  rm -f -- "$FZFTAB_WORK" "$FZX_SESSION_DIR/state/theme_pending"
}

# fzftab::save: the working copy into the colors file, under the file's leading comment lines; open shells
# read it at their next prompt (fzf-tab.zsh checks the file's time)
fzftab::save() {
  local file="${FZX_FZFTAB_COLORS_FILE:-}" head="" rows
  [[ -n "$file" ]] || { printf 'fzftab: FZX_FZFTAB_COLORS_FILE is not set\n' >&2; return 1; }
  fzftab::_load || return 1
  rows="$(cat "$FZFTAB_WORK")"
  if [[ "$rows" == "$(fzftab::saved)" ]]; then
    printf 'fzftab: nothing to save\n' >&2
    return 1
  fi
  [[ -r "$file" ]] && head="$(awk '/^#/ { print; next } { exit }' "$file")"
  mkdir -p -- "$(dirname -- "$file")"
  printf '%s%s%s\n' "$head" "${head:+$'\n'}" "$rows" > "$file.tmp" && mv -f -- "$file.tmp" "$file" || return 1
  fzftab::revert
  printf 'fzftab: saved %s\n' "$file"
}

# fzftab::action <remove|up|down|revert|save> <ids...>
fzftab::action() {
  local action="${1:-}"
  shift
  case "$action" in
    remove) fzftab::remove "$@" ;;
    up) fzftab::move -1 "${1:-}" ;;
    down) fzftab::move 1 "${1:-}" ;;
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

# fzftab::transform <edit ID STYLE SGR | new>
#   edit  enter: the picker for a map, cycle or seen row (a seen name gets a pattern of its own)
#   new   alt-n: in groups, a pattern from the query (an existing one is edited); in cycle, one more color
fzftab::transform() {
  local act
  case "${1:-}" in
    edit)
      [[ "${2:-}" == map:* || "${2:-}" == cycle:* || "${2:-}" == seen:* ]] || { printf 'bell'; return 0; }
      fzftab::_pick "${2:-}" "${3:-}" "${4:-}"
      ;;
    new)
      case "${FZX_MODE:-groups}" in
        groups)
          if [[ -z "${FZF_QUERY:-}" ]]; then
            fzx::require callback
            fzx::footer_note "type the new pattern (a zsh glob, as *name*) first, then alt-n" "${FZX_COLORS[notify_fail]:-}" act
            printf '%s' "$act"
            return 0
          fi
          fzftab::_pick "map:$FZF_QUERY" "" ""
          ;;
        cycle) fzftab::_pick cycle:new "" "" ;;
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
