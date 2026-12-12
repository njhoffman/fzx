#!/usr/bin/env bash
# fzx source. history: one row per entry (lib/snapshot.sh), newest first: "entry<TAB>display", the display being the
# module's icon, module:mode, age, directory, the selection's size, the query and the item under the cursor.

# fzx::_fm_ago <ms> <now ms> <var>: "12s", "5m", "3h", "2d"
fzx::_fm_ago() {
  local _s=$((($2 - $1) / 1000)) _o
  ((_s < 0)) && _s=0
  if ((_s < 60)); then _o="${_s}s"
  elif ((_s < 3600)); then _o="$((_s / 60))m"
  elif ((_s < 86400)); then _o="$((_s / 3600))h"
  else _o="$((_s / 86400))d"; fi
  printf -v "$3" '%s' "$_o"
}

# fzx::_fm_icons <assoc var>: every module's icon, colored as the menu colors it ("" with FZX_ICONS other than nerd):
# FZX_ICON and FZX_COLORS[<module>_icon] read from each module's config.sh, then the user's override of it, in one awk
fzx::_fm_icons() {
  local -n __fi="$1"
  local _m _dir _d _files=() _i _c
  local -A _seen=()
  [[ "${FZX_ICONS:-nerd}" == nerd ]] || return 0
  local IFS=:
  for _d in $FZX_MODULE_PATH; do
    for _dir in "$_d"/*/; do
      _dir="${_dir%/}" _m="${_dir##*/}"
      [[ -z "${_seen[$_m]:-}" && -f "$_dir/module.sh" ]] || continue
      _seen[$_m]=1
      [[ -f "$_dir/config.sh" ]] && _files+=("$_dir/config.sh")
      [[ -f "$FZX_CONFIG_DIR/modules/$_m/config.sh" ]] && _files+=("$FZX_CONFIG_DIR/modules/$_m/config.sh")
    done
  done
  ((${#_files[@]})) || return 0
  while IFS=$'\t' read -r _m _i _c; do
    [[ -n "$_i" ]] && __fi["$_m"]=$'\e['"${_c:-0}m$_i"$'\e[0m'
  done < <(awk '
    FNR == 1 { n = split(FILENAME, p, "/"); m = p[n - 1]; mods[m] = 1 }
    /^FZX_ICON=/ { v = $0; sub(/^FZX_ICON="?/, "", v); sub(/".*$/, "", v); icon[m] = v }
    index($0, "FZX_COLORS[" m "_icon]=") == 1 { v = $0; sub(/^[^=]*="?/, "", v); sub(/".*$/, "", v); color[m] = v }
    END { for (m in mods) printf "%s\t%s\t%s\n", m, icon[m], color[m] }' "${_files[@]}")
}

# fzx::_fm_item <line> <var>: a saved line as a row shows it, near enough: its tab fields after the first (the
# first is most modules' hidden id), colors and tabs gone
fzx::_fm_item() {
  local _l="$1"
  _l="$(printf '%s' "$_l" | sed $'s/\e\\[[0-9;:?]*[A-Za-z]//g')"
  [[ "$_l" == *$'\t'* ]] && _l="${_l#*$'\t'}"
  _l="${_l//$'\t'/  }"
  printf -v "$2" '%s' "$_l"
}

fzx::_fm_history() {
  local entries e dir module mode at now ago cwd q n cur item icon
  local -A icons=()
  local d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" b=$'\e[1m' r=$'\e[0m'
  [[ -n "${NO_COLOR:+x}" ]] && d="" b="" r=""
  fzx::require snapshot
  fzx::snap_entries entries
  ((${#entries[@]})) || return 0
  fzx::_fm_icons icons
  fzx::now_ms now
  for e in "${entries[@]}"; do
    dir="$FZX_SNAPSHOT_DIR/$e"
    module="" mode="" at=0 cwd="" q="" n=0 cur="" item=""
    fzx::_kv_get "$dir/module" module || continue
    fzx::_kv_get "$dir/state/mode" mode || :
    fzx::_kv_get "$dir/at" at || :
    fzx::_kv_get "$dir/cwd" cwd || :
    fzx::_kv_get "$dir/q" q || :
    fzx::_kv_get "$dir/n" n || :
    [[ -s "$dir/cur" ]] && { IFS= read -r cur < "$dir/cur" || :; }
    [[ -n "$cur" ]] && fzx::_fm_item "$cur" item
    fzx::_fm_ago "$at" "$now" ago
    icon="${icons[$module]:-}"
    [[ -n "$icon" && -n "${NO_COLOR:+x}" ]] && icon="$(printf '%s' "$icon" | sed $'s/\e\\[[0-9;]*m//g')"
    printf '%s\t%s%s%-22s%s %s%4s%s  %-28s' "$e" "${icon:+$icon }" "$b" "$module${mode:+:$mode}" "$r" "$d" "$ago" "$r" "${cwd/#$HOME/\~}"
    [[ "$n" =~ ^[1-9][0-9]*$ ]] && printf '  %s[%s selected]%s' "$d" "$n" "$r"
    [[ -n "$q" ]] && printf '  %sq:%s %s' "$d" "$r" "${q//[$'\t\n']/ }"
    [[ -n "$item" ]] && printf '  %s>%s %.60s' "$d" "$r" "$item"
    printf '\n'
  done
}

fzx::source() {
  case "${FZX_MODE:-history}" in
    history) fzx::_fm_history ;;
    *)
      printf 'fzx: unknown mode: %s\n' "$FZX_MODE" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" fzx
  fzx::source "$@"
}
