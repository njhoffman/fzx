#!/usr/bin/env bash
# fit: a popup sized to its rows (the `fit` placement, and plain popups of a module with FZX_POPUP_FIT=1). The
# source's rows are measured (how many, and the widest display), the popup is as large as they and fzf's chrome
# need, plus the preview's share when it stands beside or under the list, and never smaller than FZX_POPUP_MIN
# nor larger than the window. Measured on the source's first FZX_POPUP_FIT_SAMPLE rows as they come (fzx::fit_measured, from the source callback), and
# kept for the next launch of the same module and view in FZX_CACHE_DIR/fit. A launch
# with no measurement yet opens at the plain popup's size and is resized once its source has run.
# Loaded by the launch and by callbacks: needs core, log and session.

# fzx::fit_on: this launch sizes its popup to its rows (meta/fit, set by fzx::_placement)
fzx::fit_on() {
  local _on=0
  fzx::meta_get fit _on 2> /dev/null || :
  [[ "$_on" == 1 ]]
}

# fzx::fit_measure: the rows on stdin as "ROWS WIDTH": how many items, and the widest display, colors left out;
# only the first FZX_POPUP_FIT_SAMPLE (100) are read, so a long list or a stream is measured at once.
# The display is the --with-nth fields when the rows are tab-separated (meta/fit_fields, set at launch:
# N, -N and N..M lists), else the whole row. With --read0 an item's lines all count, its widest line its width.
fzx::fit_measure() {
  local _fields="" _r=0 _max="${FZX_POPUP_FIT_SAMPLE:-100}"
  fzx::meta_get fit_fields _fields 2> /dev/null || :
  fzx::meta_get read0 _r 2> /dev/null || :
  [[ "$_max" =~ ^[1-9][0-9]*$ ]] || _max=100
  LC_ALL=C.UTF-8 awk -v fields="$_fields" -v read0="$_r" -v max="$_max" '
    BEGIN {
      if (read0 == 1) RS = "\0"
      nf = split(fields, spec, ",")
    }
    function shown(line,  n, i, j, a, b, out, parts, r) {
      if (nf == 0 || index(line, "\t") == 0) return line
      n = split(line, parts, "\t"); out = ""
      for (i = 1; i <= nf; i++) {
        if (spec[i] ~ /\.\./) {
          split(spec[i], r, /\.\./)
          a = r[1] == "" ? 1 : r[1] + 0; b = r[2] == "" ? n : r[2] + 0
        } else {
          a = spec[i] + 0; b = a
        }
        if (a < 0) a = n + a + 1
        if (b < 0) b = n + b + 1
        for (j = a; j <= b && j <= n; j++) if (j >= 1) out = out (out == "" ? "" : " ") parts[j]
      }
      return out
    }
    {
      rows++
      s = shown($0)
      gsub(/\033\[[0-9;:]*[A-Za-z]/, "", s)
      gsub(/\t/, "        ", s)
      m = split(s, l, "\n")
      for (i = 1; i <= m; i++) if (length(l[i]) > w) w = length(l[i])
      # enough to size a popup: more rows than this fill the window anyway
      if (rows >= max) exit
    }
    END { printf "%d %d\n", rows, w }
  '
}

# fzx::_fit_cache_path <var>: where the next launch of this module and view finds its last measurement
fzx::_fit_cache_path() {
  local __fc_view
  fzx::require components
  fzx::data_key __fc_view
  printf -v "$1" '%s/fit/%s/%s' "$FZX_CACHE_DIR" "$FZX_MODULE" "${__fc_view//\//%}"
}

# fzx::fit_size <var>: the rows of the view on screen as "ROWS WIDTH": its cached data when the session has it
# (measured now), else the last measurement of the module and view (FZX_CACHE_DIR/fit). Fails when there is none.
fzx::fit_size() {
  local __fsz_view __fsz_data __fsz_size="" __fsz_file
  fzx::require components
  fzx::data_key __fsz_view
  fzx::data_path __fsz_data "$__fsz_view"
  if [[ -s "$__fsz_data" ]]; then
    __fsz_size="$(fzx::fit_measure < "$__fsz_data")"
  else
    fzx::_fit_cache_path __fsz_file
    [[ -f "$__fsz_file" ]] && read -r __fsz_size < "$__fsz_file"
  fi
  [[ "$__fsz_size" =~ ^[0-9]+\ [0-9]+$ ]] || return 1
  printf -v "$1" '%s' "$__fsz_size"
}

# fzx::fit_geometry <rows> <width> <window cols> <window rows> <var>: the popup spec ("center,W,H") for that many
# rows that wide. The list takes the width plus FZX_POPUP_FIT_COLS (pointer, gutter, scrollbar, borders) and
# the rows plus FZX_PREVIEW_FIT_ROWS (prompt, info, header, footer, borders). A preview (meta/fit_preview, the
# module's --preview-window, with the FZX_PREVIEW_LAYOUTS entry for the popup's width on top) beside the list
# widens it by its share, one above or below adds its rows; hidden, or no preview, adds nothing. Then it is
# kept between FZX_POPUP_MIN (cols rows) and the window.
fzx::fit_geometry() {
  local _rows="$1" _w="$2" _ww="$3" _wh="$4" _var="$5" _pw _ph _side="" _size="" _W _H _min_w=60 _min_h=12
  local _pad_c="${FZX_POPUP_FIT_COLS:-6}" _pad_r="${FZX_PREVIEW_FIT_ROWS:-8}" _m
  [[ "${FZX_POPUP_MIN[0]:-}" =~ ^[0-9]+$ ]] && _min_w="${FZX_POPUP_MIN[0]}"
  [[ "${FZX_POPUP_MIN[1]:-}" =~ ^[0-9]+$ ]] && _min_h="${FZX_POPUP_MIN[1]}"
  fzx::meta_get preview_fit_rows _m 2> /dev/null && [[ "$_m" =~ ^[0-9]+$ ]] && _pad_r="$_m"
  _pw=$((_w + _pad_c)) _ph=$((_rows + _pad_r))
  _W=$(fzx::_fit_clamp "$_pw" "$_min_w" "$_ww")
  fzx::_fit_preview "$_W" _side _size
  if [[ "$_side" == left || "$_side" == right ]]; then
    # beside the list: the popup is wider by the preview's share; at that width the layouts may put it under
    _W=$(fzx::_fit_clamp "$(fzx::_fit_grow "$_pw" "$_size")" "$_min_w" "$_ww")
    fzx::_fit_preview "$_W" _side _size
    [[ "$_side" == left || "$_side" == right ]] || _W=$(fzx::_fit_clamp "$_pw" "$_min_w" "$_ww")
  fi
  _H="$_ph"
  [[ "$_side" == up || "$_side" == down ]] && _H="$(fzx::_fit_grow "$_ph" "$_size")"
  _H=$(fzx::_fit_clamp "$_H" "$_min_h" "$_wh")
  printf -v "$_var" 'center,%s,%s' "$_W" "$_H"
}

# fzx::_fit_clamp <n> <min> <max>: n, at least min, at most max (the window wins over the minimum)
fzx::_fit_clamp() {
  local n="$1"
  ((n < $2)) && n="$2"
  ((n > $3)) && n="$3"
  printf '%s' "$n"
}

# fzx::_fit_grow <n> <size>: n cells of list made room for a preview of SIZE (N% of the whole, or N cells, plus
# its border)
fzx::_fit_grow() {
  local n="$1" s="$2"
  if [[ "$s" =~ ^([0-9]+)%$ ]]; then
    local p="${BASH_REMATCH[1]}"
    ((p >= 95)) && p=95
    printf '%s' $(((n * 100 + 99 - p) / (100 - p)))
  elif [[ "$s" =~ ^[0-9]+$ ]]; then
    printf '%s' $((n + s + 2))
  else
    printf '%s' "$n"
  fi
}

# fzx::_fit_preview <popup cols> <side var> <size var>: where the preview stands in a popup that wide and how
# large it is: the module's --preview-window (meta/fit_preview; "" without a preview) under the
# FZX_PREVIEW_LAYOUTS entry for fzf's width there (4 less: fzx's border); side "" when there is none or it is
# hidden. fzf's default is right,50%.
fzx::_fit_preview() {
  local __fp_cols="$1" __fp_base="" __fp_entry="" __fp_spec __fp_tok __fp_side="" __fp_size="" __fp_hidden=0 __fp_has=0
  fzx::meta_get fit_preview __fp_base 2> /dev/null && __fp_has=1
  ((__fp_has)) || { printf -v "$2" '' && printf -v "$3" ''; return 0; }
  fzx::require layout
  __fp_spec="$__fp_base"
  if fzx::layout_pick "$((__fp_cols - 4))" __fp_entry; then
    __fp_entry="${__fp_entry#*:}"
    __fp_spec+=",${__fp_entry%\~}"
  fi
  __fp_side=right __fp_size=50%
  local IFS=,
  for __fp_tok in $__fp_spec; do
    case "$__fp_tok" in
      up | down | left | right | top | bottom)
        __fp_side="$__fp_tok"
        [[ "$__fp_tok" == top ]] && __fp_side=up
        [[ "$__fp_tok" == bottom ]] && __fp_side=down
        ;;
      [0-9]* | [0-9]*%) [[ "$__fp_tok" =~ ^[0-9]+%?$ ]] && __fp_size="$__fp_tok" ;;
      hidden) __fp_hidden=1 ;;
      nohidden) __fp_hidden=0 ;;
    esac
  done
  ((__fp_hidden)) && __fp_side="" __fp_size=""
  printf -v "$2" '%s' "$__fp_side"
  printf -v "$3" '%s' "$__fp_size"
}

# fzx::fit_opts <var>: the popup spec for this launch, from fzx::fit_size and the window; fails when there is no
# measurement yet or no window size (the caller opens at the plain popup's size, and the source's measurement
# resizes it)
fzx::fit_opts() {
  local __fo_size __fo_ww __fo_wh
  fzx::fit_size __fo_size || return 1
  fzx::window_size __fo_ww __fo_wh || return 1
  fzx::fit_geometry "${__fo_size% *}" "${__fo_size#* }" "$__fo_ww" "$__fo_wh" "$1"
}

# fzx::fit_measured <rows width>: the source has run: its measurement into the module's cache,
# and, when this launch had none (meta/fit_pending), the fzf on screen is told to relayout (resized once; a
# launch that had one is not resized again as its list changes)
fzx::fit_measured() {
  local size="$1" file pending=0 sock copy=""
  [[ "$size" =~ ^[0-9]+\ [0-9]+$ ]] || return 0
  fzx::_fit_cache_path file
  local tmp
  { mkdir -p -- "${file%/*}" && fzx::mktemp tmp && printf '%s\n' "$size" > "$tmp" && mv -f -- "$tmp" "$file"; } 2> /dev/null ||
    fzx::log warn "fit: could not write $file"
  fzx::meta_get fit_pending pending 2> /dev/null || :
  [[ "$pending" == 1 ]] || return 0
  fzx::meta_set fit_pending 0
  sock="$FZX_SESSION_DIR/fzf.sock"
  [[ -S "$sock" ]] || return 0
  fzx::log info "fit: measured $size, relayout"
  fzx::require snapshot
  [[ ! -d "$FZX_SESSION_DIR/snap" ]] || fzx::snap_copy "$FZX_SESSION_DIR" copy
  (command curl -s -m 2 --unix-socket "$sock" -X POST http://localhost \
    --data-binary "${copy}transform:$(printf '%q' "$FZX_BIN") _cb nav relayout" > /dev/null 2>&1 3>&- &)
}

# fzx::fit_setup <on>: at launch, after the options: whether this launch fits (meta/fit), and what the
# measurement and the geometry read: the display fields (meta/fit_fields: --with-nth with a tab
# delimiter) and the preview (meta/fit_preview: the last --preview-window; none without --preview)
fzx::fit_setup() {
  local _o _with="" _tab=0 _pv="" _has=0
  fzx::meta_set fit "$1"
  fzx::meta_set fit_pending 0
  [[ "$1" == 1 ]] || return 0
  for _o in "${FZX_OPTS[@]}"; do
    case "$_o" in
      --with-nth=*) _with="${_o#--with-nth=}" ;;
      "--delimiter="$'\t' | --delimiter='\t') _tab=1 ;;
      --preview=* | --preview) _has=1 ;;
      --preview-window=*) _pv="${_o#--preview-window=}" ;;
      --no-preview) _has=0 ;;
    esac
  done
  ((_tab)) || _with=""
  [[ "$_with" =~ ^[0-9,.-]+$ ]] || _with=""
  fzx::meta_set fit_fields "$_with"
  if ((_has)); then
    fzx::meta_set fit_preview "$_pv"
  else
    rm -f -- "$FZX_SESSION_DIR/meta/fit_preview"
  fi
}
