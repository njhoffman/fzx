#!/usr/bin/env bash
# fzx source. history: one row per entry (lib/snapshot.sh), newest first: "entry<TAB>display", the display being the
# module's icon, module:mode, age, directory, the selection's size, the query and the item under the cursor.

# fzx::_fm_ago <ms> <now ms> <var>: "12s", "5m", "3h", "2d"; "-" for a time that is none (an empty file)
fzx::_fm_ago() {
  [[ "$1" =~ ^[0-9]+$ ]] || { printf -v "$3" '%s' -; return 0; }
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
  # the palette the colors name
  fzx::require log config
  ((${#FZX_PALETTE_BASE[@]})) || fzx::config_load "" ""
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
    # $'\U...' in a config: its escapes
    [[ "$_i" == "\$'"* ]] && { _i="${_i#"\$'"}" && _i="${_i%"'"}" && printf -v _i '%b' "$_i"; }
    [[ "$_c" == *@* ]] && fzx::palette_sgr "$_c" _c
    [[ -n "$_i" ]] && __fi["$_m"]=$'\e['"${_c:-0}m$_i"$'\e[0m'
  done < <(awk '
    FNR == 1 { n = split(FILENAME, p, "/"); m = p[n - 1]; mods[m] = 1 }
    # unquote(v): a value in double or single quotes, or none, without them and what follows; $'...' kept whole
    function unquote(v,   q, k) {
      if (substr(v, 1, 2) == "$\047") { k = index(substr(v, 3), "\047"); return k ? substr(v, 1, k + 2) : v }
      q = substr(v, 1, 1)
      if (q == "\"" || q == "\047") { v = substr(v, 2); k = index(v, q); return k ? substr(v, 1, k - 1) : v }
      sub(/[ \t#].*$/, "", v)
      return v
    }
    /^FZX_ICON=/ { v = $0; sub(/^FZX_ICON=/, "", v); icon[m] = unquote(v) }
    index($0, "FZX_COLORS[" m "_icon]=") == 1 { v = $0; sub(/^[^=]*=/, "", v); color[m] = unquote(v) }
    END { for (m in mods) printf "%s\t%s\t%s\n", m, icon[m], color[m] }' "${_files[@]}")
}

# fzx::_fm_item <line> <var>: a saved line as a row shows it, near enough: its tab fields after the first (the
# first is most modules' hidden id), colors and tabs gone
fzx::_fm_item() {
  local _l="$1"
  fzx::_fm_plain _l
  [[ "$_l" == *$'\t'* ]] && _l="${_l#*$'\t'}"
  _l="${_l//$'\t'/  }"
  printf -v "$2" '%s' "$_l"
}

# fzx::_fm_plain <var>: the variable's text without its escape sequences (no fork)
fzx::_fm_plain() {
  local -n __fp="$1"
  local _re=$'\e''\[[0-9;:?]*[A-Za-z]'
  while [[ "$__fp" =~ $_re ]]; do __fp="${__fp//"${BASH_REMATCH[0]}"/}"; done
}

# fzx::_fm_cut <text> <width> <var>: the text cut to width characters, not bytes (a multibyte one stays whole)
fzx::_fm_cut() {
  local LC_ALL=C.UTF-8
  printf -v "$3" '%s' "${1:0:$2}"
}

# fzx::_fm_pad <text> <width> <var>: the text padded with spaces to width characters (bash's printf pads by bytes)
fzx::_fm_pad() {
  local LC_ALL=C.UTF-8 _p=""
  ((${#1} < $2)) && printf -v _p '%*s' $(($2 - ${#1})) ''
  printf -v "$3" '%s' "$1$_p"
}

fzx::_fm_history() {
  local entries e dir module mode at now ago cwd q n cur item icon name
  local -A icons=()
  local d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" b=$'\e[1m' r=$'\e[0m'
  [[ -n "${NO_COLOR:+x}" ]] && d="" b="" r=""
  fzx::require snapshot
  fzx::snap_entries entries
  ((${#entries[@]})) || { fzx::note_row 1 "no ended sessions yet: each session tree that ends is kept here, to reopen"; return 0; }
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
    [[ -n "$icon" && -n "${NO_COLOR:+x}" ]] && fzx::_fm_plain icon
    # the name and directory padded, and the item cut, by characters
    fzx::_fm_pad "$module${mode:+:$mode}" 22 name
    fzx::tilde "$cwd" cwd
    fzx::_fm_pad "$cwd" 28 cwd
    [[ -n "$item" ]] && fzx::_fm_cut "$item" 60 item
    printf '%s\t%s%s%s%s %s%4s%s  %s' "$e" "${icon:+$icon }" "$b" "$name" "$r" "$d" "$ago" "$r" "$cwd"
    [[ "$n" =~ ^[1-9][0-9]*$ ]] && printf '  %s[%s selected]%s' "$d" "$n" "$r"
    [[ -n "$q" ]] && printf '  %sq:%s %s' "$d" "$r" "${q//[$'\t\n']/ }"
    [[ -n "$item" ]] && printf '  %s>%s %s' "$d" "$r" "$item"
    printf '\n'
  done
}

# fzx::_fm_dur <ms> <var>: "84ms", "1.4s", "2m05s"; "-" stays
fzx::_fm_dur() {
  local _ms="$1" _o
  if [[ ! "$_ms" =~ ^[0-9]+$ ]]; then _o=-
  elif ((_ms < 1000)); then _o="${_ms}ms"
  elif ((_ms < 60000)); then printf -v _o '%d.%ds' $((_ms / 1000)) $((_ms % 1000 / 100))
  elif ((_ms < 3600000)); then printf -v _o '%dm%02ds' $((_ms / 60000)) $((_ms % 60000 / 1000))
  else printf -v _o '%dh%02dm' $((_ms / 3600000)) $((_ms % 3600000 / 60000)); fi
  printf -v "$2" '%s' "$_o"
}

# fzx::_fm_table <file>: fzx::stats_modules into FILE (a session's times.tsv, which the preview reads)
fzx::_fm_table() {
  fzx::require stats
  fzx::stats_modules > "$1"
}

# times: a header row, then a row per module that has run or loaded, most runs first: icon, module, runs, last
# use, slow source loads, source p50 and p95
fzx::_fm_times() {
  local table m runs last p50 p95 slow src now ago icon a b c d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" bo=$'\e[1m' r=$'\e[0m'
  local -A icons=()
  [[ -n "${NO_COLOR:+x}" ]] && d="" bo="" r=""
  if [[ -n "${FZX_SESSION_DIR:-}" && -d "$FZX_SESSION_DIR" ]]; then
    table="$FZX_SESSION_DIR/times.tsv"
  else
    fzx::mktemp table
    trap 'rm -f -- "$table"' RETURN
  fi
  fzx::_fm_table "$table"
  fzx::_fm_icons icons
  fzx::now_ms now
  # the header row as every list has it (lib/header.sh): the list is not sorted by a column, so none is marked; an
  # empty cell of no width makes the two-space gaps the rows have
  fzx::require header
  FZX_SORT_HEADER=1 fzx::header_print 1 "" "" 1 0 MODULE 14 0 RUNS 6 1 "" 0 0 "LAST USED" 9 1 "" 0 0 SLOW 5 1 "" 0 0 \
    "SRC P50" 8 1 "" 0 0 "SRC P95" 8 1
  while IFS=$'\t' read -r m runs last _ _ src p50 p95 _ slow _; do
    [[ "$m" == module ]] && continue
    ((runs > 0 || src > 0)) || continue
    fzx::_fm_ago "$last" "$now" ago
    fzx::_fm_dur "$p50" a
    fzx::_fm_dur "$p95" b
    c="$slow"
    ((src > 0)) || c=-
    icon="${icons[$m]:-}"
    [[ -n "$icon" && -n "${NO_COLOR:+x}" ]] && icon="$(printf '%s' "$icon" | sed $'s/\e\\[[0-9;]*m//g')"
    printf '%s\t%s\t%s %s%-14s%s %6s  %9s  %5s  %8s  %8s\n' "$runs" "$m" "${icon:- }" "$bo" "$m" "$r" "$runs" "$ago ago" "$c" "$a" "$b"
  done < "$table" | sort -t$'\t' -k1,1nr -k2,2 | cut -f2- | fzx::or_note 1 "no runs recorded yet"
}

# stats: a header row, then a row per module used, most runs first: icon, module, runs, accepted and aborted,
# actions, navigation, last use
fzx::_fm_stats() {
  local table m runs last acc abo act nav now ago icon d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" bo=$'\e[1m' r=$'\e[0m'
  local -A icons=()
  [[ -n "${NO_COLOR:+x}" ]] && d="" bo="" r=""
  fzx::mktemp table
  trap 'rm -f -- "$table"' RETURN
  fzx::_fm_table "$table"
  fzx::_fm_icons icons
  fzx::now_ms now
  fzx::require header
  FZX_SORT_HEADER=1 fzx::header_print 1 "" "" 1 0 MODULE 14 0 RUNS 6 1 "" 0 0 ACCEPT 6 1 "" 0 0 ABORT 6 1 "" 0 0 \
    ACTIONS 7 1 "" 0 0 NAV 5 1 "" 0 0 "LAST USED" 9 1
  while IFS=$'\t' read -r m runs last _ _ _ _ _ _ _ _ _ _ acc abo act _ _ nav _; do
    [[ "$m" == module ]] && continue
    ((runs + act + nav > 0)) || continue
    fzx::_fm_ago "$last" "$now" ago
    icon="${icons[$m]:-}"
    [[ -n "$icon" && -n "${NO_COLOR:+x}" ]] && icon="$(printf '%s' "$icon" | sed $'s/\e\\[[0-9;]*m//g')"
    printf '%s\t%s\t%s\t%s %s%-14s%s %6s  %6s  %6s  %7s  %5s  %9s\n' "$runs" "$act" "$m" "${icon:- }" "$bo" "$m" "$r" \
      "$runs" "$acc" "$abo" "$act" "$nav" "$ago ago"
  done < "$table" | sort -t$'\t' -k1,1nr -k2,2nr -k3,3 | cut -f3- | fzx::or_note 1 "no runs recorded yet"
}

fzx::source() {
  case "${FZX_MODE:-history}" in
    history) fzx::_fm_history ;;
    times) fzx::_fm_times ;;
    stats) fzx::_fm_stats ;;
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
