#!/usr/bin/env bash
# layout: the preview window picked from the terminal width (FZX_PREVIEW_LAYOUTS), applied on fzf's start
# and resize events through `fzx _cb layout`. Loaded by callbacks: needs only core, log and session.

# fzx::layout_entries <var>: FZX_PREVIEW_LAYOUTS as kept in the session meta (opts_build writes it), an
# array of "MINCOLS:SPEC"
fzx::layout_entries() {
  local _raw=""
  fzx::meta_get preview_layouts _raw || :
  IFS=$'\t' read -ra "$1" <<< "$_raw"
}

# fzx::breakpoint_pick <cols> <var> <entry...>: of "MINCOLS:SPEC" entries, the one with the largest MINCOLS
# that is <= cols (FZX_PREVIEW_LAYOUTS, FZX_POPUP_LAYOUTS); entries not starting with a number are skipped;
# fails when none fits
fzx::breakpoint_pick() {
  local _cols="$1" _var="$2" _e _best="" _min=-1
  shift 2
  for _e in "$@"; do
    [[ "$_e" =~ ^[0-9]+: ]] || continue
    ((${_e%%:*} <= _cols && ${_e%%:*} > _min)) || continue
    _min="${_e%%:*}" _best="$_e"
  done
  [[ -n "$_best" ]] || return 1
  printf -v "$_var" '%s' "$_best"
}

# fzx::layout_pick <cols> <var>: the session's preview layout entry for that width; fails when none is
fzx::layout_pick() {
  local _entries=()
  fzx::layout_entries _entries
  fzx::breakpoint_pick "$1" "$2" "${_entries[@]}"
}

# fzx::layout <start|resize>: prints change-preview-window(...) for the entry the width falls in.
# A resize within the same entry prints nothing, so a manual toggle stays. A preview the user hid (hidden
# now while the last entry applied shows it) stays hidden when the entry changes: the new spec is applied
# with ",hidden", so toggling it back shows the new layout. One the user showed while the entry hides it
# stays shown. Across become() the hidden state rides along in state/preview_hidden (fzx::layout_save).
# fit: after a result, an entry ending in "~" has the preview take the rows the list leaves (fzx::_layout_fit).
fzx::layout() {
  local event="${1:-resize}" entry prev="" spec prev_spec user_hidden=0 flag="" fit=0
  fzx::layout_pick "${FZF_COLUMNS:-0}" entry || return 0
  fzx::state_get layout prev || :
  spec="${entry#*:}"
  [[ "$spec" == *"~" ]] && fit=1 spec="${spec%\~}"
  prev_spec="${prev#*:}"
  prev_spec="${prev_spec%\~}"
  if [[ "$event" == fit ]] || { ((fit)) && [[ "$event" == resize && "$entry" == "$prev" ]]; }; then
    ((fit)) && fzx::_layout_fit "$spec"
    return 0
  fi
  if [[ "$event" == start ]]; then
    fzx::state_get preview_hidden flag || :
    [[ "$flag" == 1 ]] && user_hidden=1
  else
    [[ "$entry" == "$prev" ]] && return 0
    [[ -z "${FZF_PREVIEW_COLUMNS:-}" && -n "$prev" && "$prev_spec" != hidden ]] && user_hidden=1
  fi
  fzx::state_set layout "$entry"
  local note=""
  ((user_hidden)) && note=" (kept hidden)"
  fzx::log info "layout $event ${FZF_COLUMNS:-?} cols: ${prev:-none} -> $entry$note"
  if [[ "$spec" == hidden ]]; then
    # shown by hand while the previous entry hid it: leave it
    [[ "$event" == resize && -n "${FZF_PREVIEW_COLUMNS:-}" && "$prev_spec" == hidden ]] && return 0
    printf 'change-preview-window(hidden)'
  elif ((user_hidden)); then
    fzx::_layout_wrap spec
    printf 'change-preview-window(%s)' "${spec:+$spec,}hidden"
  elif [[ -n "$spec" || "$event" == resize ]]; then
    # an empty spec is the module's own --preview-window, which a new fzf already has
    # into a "~" entry: the height the rows here leave at once, not from the next query
    ((fit)) && [[ "$event" == resize ]] && fzx::_layout_fit_spec "$spec" spec
    fzx::_layout_wrap spec
    printf 'change-preview-window(%s)' "$spec"
  fi
}

# fzx::_layout_wrap <spec var>: the spec with wrap or nowrap added while the wrap key has changed it (it keeps
# state/preview_wrap, lib/opts.sh; meta/preview_wrap is how the preview starts): a new window starts over
fzx::_layout_wrap() {
  local _lw_on=0
  [[ -e "$FZX_SESSION_DIR/state/preview_wrap" ]] || return 0
  fzx::meta_get preview_wrap _lw_on 2> /dev/null || :
  if [[ ",${!1}," == *,nowrap,* ]]; then _lw_on=0; elif [[ ",${!1}," =~ ,wrap(-word)?, ]]; then _lw_on=1; fi
  if [[ "$_lw_on" == 1 ]]; then printf -v "$1" '%s' "${!1:+${!1},}nowrap"; else printf -v "$1" '%s' "${!1:+${!1},}wrap"; fi
}

# fzx::_layout_fit_spec <spec> <var>: an up or down spec as tall as the rows the list leaves, where that is more than
# its own size; else the spec as it is
fzx::_layout_fit_spec() {
  local _fs_dir _fs_rest _fs_base _fs_rows=8 _fs_read0=0 _fs_lines="${FZF_LINES:-0}" _fs_want
  printf -v "$2" '%s' "$1"
  [[ "$1" =~ ^(up|down),([0-9]+)(%?)(,.*)?$ ]] || return 0
  _fs_dir="${BASH_REMATCH[1]}" _fs_rest="${BASH_REMATCH[4]}" _fs_base="${BASH_REMATCH[2]}"
  [[ -n "${BASH_REMATCH[3]}" ]] && _fs_base=$((_fs_lines * _fs_base / 100))
  fzx::meta_get read0 _fs_read0 2> /dev/null || :
  [[ "$_fs_read0" == 1 ]] && return 0
  fzx::meta_get preview_fit_rows _fs_rows 2> /dev/null || :
  _fs_want=$((_fs_lines - ${FZF_MATCH_COUNT:-0} - _fs_rows))
  ((_fs_want > _fs_lines - _fs_rows - 3)) && _fs_want=$((_fs_lines - _fs_rows - 3))
  ((_fs_want > _fs_base)) && printf -v "$2" '%s,%s%s' "$_fs_dir" "$_fs_want" "$_fs_rest"
  return 0
}

# fzx::_layout_fit <spec>: change-preview-window(...) for an up or down preview as tall as the rows the list leaves
# (FZF_LINES less the matches and FZX_PREVIEW_FIT_ROWS, meta/preview_fit_rows, what fzf draws around them), never
# shorter than the spec's own size. Nothing when it has that height already, is hidden, or stands beside the list
# (changed by hand), or when an item can span lines (--read0).
fzx::_layout_fit() {
  local _spec="$1" _new _base _lines="${FZF_LINES:-0}"
  [[ -n "${FZF_PREVIEW_LINES:-}" && "$_spec" =~ ^(up|down),([0-9]+)(%?)(,.*)?$ ]] || return 0
  _base="${BASH_REMATCH[2]}"
  [[ -n "${BASH_REMATCH[3]}" ]] && _base=$((_lines * _base / 100))
  ((${FZF_PREVIEW_COLUMNS:-0} >= ${FZF_COLUMNS:-0} - 8)) || return 0
  fzx::_layout_fit_spec "$_spec" _new
  if [[ "$_new" != "$_spec" ]]; then
    _base="${_new#*,}" _base="${_base%%,*}"
    ((FZF_PREVIEW_LINES >= _base - 1 && FZF_PREVIEW_LINES <= _base)) && return 0
  else
    local _read0=0
    fzx::meta_get read0 _read0 2> /dev/null || :
    [[ "$_read0" == 1 ]] && return 0
    # its own size, unless it has that; its border and rounding take a row or two
    ((FZF_PREVIEW_LINES > _base + 1)) || return 0
  fi
  fzx::_layout_wrap _new
  printf 'change-preview-window(%s)' "$_new"
}

# fzx::layout_save: before become(), remember whether the user hid a preview the current entry shows
fzx::layout_save() {
  local prev=""
  fzx::state_get layout prev || return 0
  if [[ -z "${FZF_PREVIEW_COLUMNS:-}" && "${prev#*:}" != hidden ]]; then
    fzx::state_set preview_hidden 1
  else
    rm -f -- "$FZX_SESSION_DIR/state/preview_hidden"
  fi
}
