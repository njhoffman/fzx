#!/usr/bin/env bash
# nav: mode switching inside a running fzf, and navigation between sessions through become().
# Both run as `transform` callbacks: they print fzf actions on stdout.

# fzx::nav_mode <next|prev|NAME>: switch mode in place (fzf keeps running and keeps the query),
# or restart fzf when the module asks for it
fzx::nav_mode() {
  local target="${1:-next}" current mode i n idx=0
  fzx::require config opts components
  # the table first: session_modes (the modes recorded at launch) is what the switch cycles through
  fzx::comp_load_session
  fzx::session_modes
  n="${#FZX_MODES[@]}"
  ((n > 1)) || return 0
  fzx::session_mode current
  for ((i = 0; i < n; i++)); do
    [[ "${FZX_MODES[i]}" == "$current" ]] && idx="$i"
  done

  case "$target" in
    next) mode="${FZX_MODES[(idx + 1) % n]}" ;;
    prev) mode="${FZX_MODES[(idx - 1 + n) % n]}" ;;
    *)
      mode=""
      for ((i = 0; i < n; i++)); do
        [[ "${FZX_MODES[i]}" == "$target" ]] && mode="$target"
      done
      if [[ -z "$mode" ]]; then
        fzx::log error "unknown mode for $FZX_MODULE: $target (modes: ${FZX_MODES[*]})"
        printf 'fzx: unknown mode: %s\n' "$target" >&2
        return 2
      fi
      ;;
  esac

  # a mode row flagged "restart" needs options that cannot change while fzf runs (sorting, delimiter):
  # entering or leaving it restarts fzf through become() with the query kept. The header row (lib/header.sh) comes and
  # goes in place, unless the module has header lines of its own in every mode (meta/header_own)
  local h_from=0 h_to=0 _FZX_NAV_CONFIG=1
  fzx::config_load "$FZX_MODULE_DIR" "$FZX_MODULE"
  fzx::mode_has_header "$current" && h_from=1
  fzx::mode_has_header "$mode" && h_to=1
  if fzx::comp_flag mode "$current" restart || fzx::comp_flag mode "$mode" restart; then
    fzx::state_set query "${FZF_QUERY:-}"
    fzx::state_set pos 1
    fzx::require layout && fzx::layout_save
    fzx::log info "mode $current -> $mode (restart)"
    _FZX_STAT=(mode - "$current>$mode:restart" "$current")
    fzx::_nav_become "$FZX_SESSION" "$mode"
    return
  fi

  fzx::state_set mode "$mode"
  export FZX_MODE="$mode"
  fzx::log info "mode $current -> $mode"
  _FZX_STAT=(mode - "$current>$mode" "$current")
  local h_own=""
  fzx::meta_get header_own h_own 2> /dev/null || :
  if ((h_from != h_to)) && [[ "$h_own" != 1 ]]; then
    printf 'change-header-lines(%s)+' "$h_to"
    _FZX_NAV_WAIT=1
  fi
  fzx::_nav_refresh moved
}

# in place after a mode, toggle or sort change: new label and component line, the module's refresh hook
# (header, search on or off), reload from the cache of the new view (or the source when that view was
# never loaded). "moved": a new mode, whose items are others (lib/opts.sh: fzx::reload_action)
fzx::_nav_refresh() {
  local moved="${1:-}" label place reload extra="" nth=""
  # (a mode switch has loaded it already)
  [[ -n "${_FZX_NAV_CONFIG:-}" ]] || fzx::config_load "$FZX_MODULE_DIR" "$FZX_MODULE"
  fzx::comp_current
  fzx::session_title label
  # before the header: in the header position the hook's text goes to meta/header, which the header
  # callback below draws under the component line
  fzx::_nav_module_refresh extra
  fzx::_nav_place place
  # another mode may have other search scopes, or none
  if [[ -n "$moved" ]] && fzx::comp_has scope; then
    fzx::comp_scope_nth "$FZX_SCOPE" nth
    nth="+change-nth($nth)"
    _FZX_NAV_WAIT=1
  fi
  fzx::reload_action "$(fzx::cb load)" reload "$moved" keep
  # other columns to match, or a header row more or less, apply to the old list at once: it showed filtered by them, and
  # its preview ran, until the new list was in. reload-sync and wait draw it all together. Not for a list still to be made:
  # nothing can be typed while fzf waits
  if [[ -n "${_FZX_NAV_WAIT:-}" ]]; then
    local view data
    fzx::data_key view
    fzx::data_path data "$view"
    [[ -f "$data" && ! -e "$FZX_SESSION_DIR/state/fresh" ]] && reload="${reload/reload(/reload-sync(}+wait"
  fi
  printf 'change-border-label( %s )+%s%s%s+%s' "$label" "$place" "$nth" "$extra" "$reload"
}

# fzx::_nav_place <var>: the fzf action that draws the component line again. In the header the line sits above the
# module's header, which may hold any text: fetched through a callback instead of quoted into change-header(...)
fzx::_nav_place() {
  local __np_line
  if [[ "${FZX_HEADER_POSITION:-footer}" == header ]]; then
    printf -v "$1" '%s' "transform-header($(fzx::cb header))"
  else
    fzx::component_line __np_line
    printf -v "$1" '%s' "change-footer($__np_line)"
  fi
}

# fzx::nav_scope <next|prev|NAME>: the columns the query matches (change-nth); the list stays, only its matches change
fzx::nav_scope() {
  local target="${1:-next}" names=() i n idx=0 scope nth place
  fzx::require config opts components
  fzx::config_load "$FZX_MODULE_DIR" "$FZX_MODULE"
  fzx::comp_load_session
  fzx::session_modes
  fzx::session_mode FZX_MODE
  fzx::comp_current
  if ! [[ "$target" == next || "$target" == prev ]] && ! fzx::comp_field scope "$target" key _; then
    fzx::log error "unknown scope for $FZX_MODULE: $target"
    printf 'fzx: unknown scope: %s\n' "$target" >&2
    return 2
  fi
  fzx::comp_scope_names names
  n="${#names[@]}"
  # a mode without scopes, or a scope of another mode: the key does nothing
  if ((n < 2)) || { [[ "$target" != next && "$target" != prev ]] && [[ " ${names[*]} " != *" $target "* ]]; }; then
    printf 'ignore'
    return 0
  fi
  for ((i = 0; i < n; i++)); do [[ "${names[i]}" == "$FZX_SCOPE" ]] && idx="$i"; done
  case "$target" in
    next) scope="${names[(idx + 1) % n]}" ;;
    prev) scope="${names[(idx - 1 + n) % n]}" ;;
    *) scope="$target" ;;
  esac
  fzx::state_set scope "$scope"
  fzx::log info "scope $FZX_SCOPE -> $scope"
  _FZX_STAT=(scope - "$FZX_SCOPE>$scope" "$FZX_MODE")
  FZX_SCOPE="$scope"
  fzx::comp_scope_nth "$scope" nth
  fzx::_nav_place place
  printf 'change-nth(%s)+%s' "$nth" "$place"
}

# fzx::_nav_module_refresh <var>: the module's <module>::refresh hook (in its module.sh, which callbacks
# do not load otherwise; sourcing it is safe: fzx::module_main returns when sourced), run with the new
# mode, toggles, sort and the session's arguments. It sets FZX_REFRESH_HEADER (the module's header for the
# new view; unset leaves it), FZX_REFRESH_SEARCH (on or off: fzf's search, for modules whose modes differ
# in --disabled; empty leaves it) and FZX_REFRESH_CHANGE (on or off: rebind or unbind the change event,
# for a mode that reloads as you type; the module binds change at launch, unbound where it does not
# apply; empty leaves it). Into var: "+"-prefixed fzf actions, or nothing
fzx::_nav_module_refresh() {
  local _fn="${FZX_MODULE}::refresh" _act="" _h
  printf -v "$1" '%s' ""
  if ! declare -F "$_fn" > /dev/null; then
    [[ -f "$FZX_MODULE_DIR/module.sh" ]] && grep -q "^${FZX_MODULE}::refresh()" "$FZX_MODULE_DIR/module.sh" || return 0
    # shellcheck source=/dev/null
    source "$FZX_MODULE_DIR/module.sh" || return 0
    declare -F "$_fn" > /dev/null || return 0
  fi
  unset FZX_REFRESH_HEADER
  FZX_REFRESH_SEARCH="" FZX_REFRESH_CHANGE=""
  fzx::session_args
  "$_fn" || { fzx::log warn "$_fn failed"; return 0; }
  case "$FZX_REFRESH_SEARCH" in
    on) _act+="+enable-search" ;;
    off) _act+="+disable-search" ;;
  esac
  case "$FZX_REFRESH_CHANGE" in
    on) _act+="+rebind(change)" ;;
    off) _act+="+unbind(change)" ;;
  esac
  if [[ -n "${FZX_REFRESH_HEADER+set}" ]]; then
    if [[ "${FZX_HEADER_POSITION:-footer}" == header ]]; then
      fzx::meta_set header "$FZX_REFRESH_HEADER"
    elif fzx::history_prefix _h && fzx::action_arg change-header "$_h$FZX_REFRESH_HEADER" _h; then
      _act+="+$_h"
    else
      fzx::log warn "$_fn: a header change-header cannot hold: $FZX_REFRESH_HEADER"
    fi
  fi
  fzx::log debug "refresh hook: ${_act#+}"
  printf -v "$1" '%s' "$_act"
}

# fzx::nav_footer: the footer text: the component line when it sits in the footer, else nothing
fzx::nav_footer() {
  local line=""
  fzx::require config opts components
  fzx::config_load "$FZX_MODULE_DIR" "$FZX_MODULE"
  [[ "${FZX_HEADER_POSITION:-footer}" == header ]] && return 0
  fzx::comp_load_session
  fzx::session_modes
  fzx::session_mode FZX_MODE
  fzx::comp_current
  fzx::component_line line
  printf '%s\n' "$line"
}

# fzx::nav_header: the header text for header placement: the component line, then the module's header
fzx::nav_header() {
  local line h=""
  fzx::require config opts components
  fzx::config_load "$FZX_MODULE_DIR" "$FZX_MODULE"
  fzx::comp_load_session
  fzx::session_modes
  fzx::session_mode FZX_MODE
  fzx::comp_current
  fzx::component_line line
  fzx::meta_get header h || :
  local pre
  fzx::history_prefix pre
  printf '%s%s%s%s\n' "$pre" "$line" "${line:+${h:+$'\n'}}" "$h"
}

# shared tail of toggle/sort changes: a row flagged "restart" restarts fzf, otherwise refresh in place
fzx::_nav_apply() {
  local kind="$1" name="$2"
  if fzx::comp_flag "$kind" "$name" restart; then
    fzx::state_set query "${FZF_QUERY:-}"
    fzx::state_set pos 1
    fzx::require layout && fzx::layout_save
    fzx::_nav_become "$FZX_SESSION"
    return
  fi
  fzx::_nav_refresh
}

# fzx::nav_toggle <name|+N>: flip a toggle, or bring its next value; +N: the Nth of the toggles this mode has (the
# digit keys)
fzx::nav_toggle() {
  local name="${1:-}" on=() t to here=()
  fzx::require config opts components
  fzx::comp_load_session
  fzx::session_modes
  fzx::session_mode FZX_MODE
  fzx::comp_toggle_names here
  if [[ "$name" == +[1-8] ]]; then
    name="${here[${name#+} - 1]:-}"
    [[ -n "$name" ]] || { printf 'ignore'; return 0; }
  fi
  if ! fzx::comp_field toggle "$name" key _; then
    fzx::log error "unknown toggle for $FZX_MODULE: $name"
    printf 'fzx: unknown toggle: %s\n' "$name" >&2
    return 2
  fi
  # a toggle this mode does not have: its key does nothing (as a sort row's does)
  if [[ " ${here[*]} " != *" $name "* ]]; then
    printf 'ignore'
    return 0
  fi
  fzx::comp_current
  fzx::comp_next_value "$name" to
  for t in $FZX_TOGGLES; do
    [[ "${t%%=*}" == "$name" ]] || on+=("$t")
  done
  [[ -n "$to" ]] && on+=("$to")
  fzx::state_set toggles "${on[*]}"
  case "$to" in
    "") to=off ;;
    *=*) to="${to#*=}" ;;
    *) to=on ;;
  esac
  fzx::log info "toggle $name $to"
  _FZX_STAT=(toggle - "$name:$to" "$FZX_MODE")
  fzx::_nav_apply toggle "$name"
}

# fzx::_nav_header_row <var>: the list's first row as it shows (the header row, in a view that has one): the fields
# of FZF_WITH_NTH, the tabs between them one column wide as --tabstop=1 draws them, no colors. From the view's
# data, or what a source that is not cached left in state/header_row.
fzx::_nav_header_row() {
  local _file _view _row="" _read0=0 _d=$'\n' _part _out="" _i _a _b _fields=()
  fzx::data_key _view
  fzx::data_path _file "$_view"
  [[ -f "$_file" ]] || _file="$FZX_SESSION_DIR/state/header_row"
  fzx::meta_get read0 _read0 2> /dev/null || :
  [[ "$_read0" == 1 ]] && _d=""
  IFS= read -r -d "$_d" _row 2> /dev/null < "$_file" || [[ -n "$_row" ]] || return 1
  while [[ "$_row" =~ $'\e['[0-9\;:]*m ]]; do _row="${_row//"${BASH_REMATCH[0]}"/}"; done
  if [[ -z "${FZF_WITH_NTH:-}" ]]; then
    printf -v "$1" '%s' "$_row"
    return
  fi
  # by hand: read -a drops the empty fields
  _part="$_row"
  while [[ "$_part" == *$'\t'* ]]; do
    _fields+=("${_part%%$'\t'*} ")
    _part="${_part#*$'\t'}"
  done
  _fields+=("$_part")
  local _n="${#_fields[@]}" _parts=()
  IFS=, read -ra _parts <<< "$FZF_WITH_NTH"
  for _part in "${_parts[@]}"; do
    [[ "$_part" =~ ^(-?[0-9]+)?(\.\.)?(-?[0-9]+)?$ ]] || return 1
    _a="${BASH_REMATCH[1]:-1}" _b="${BASH_REMATCH[3]:-}"
    [[ -n "$_b" ]] || { if [[ -n "${BASH_REMATCH[2]}" ]]; then _b="$_n"; else _b="$_a"; fi; }
    ((_a < 0)) && _a=$((_n + _a + 1))
    ((_b < 0)) && _b=$((_n + _b + 1))
    for ((_i = _a; _i <= _b && _i <= _n; _i++)); do ((_i > 0)) && _out+="${_fields[_i - 1]}"; done
  done
  printf -v "$1" '%s' "$_out"
}

# fzx::_nav_clicked_sort <var>: the sort of the column the click-header event was on. fzf gives the place
# (FZF_CLICK_HEADER_COLUMN) and the field (FZF_CLICK_HEADER_WORD), which in a list of one displayed field is the
# whole row; so the word at that place in the header row is looked up: a sort row's column=NAME[+NAME...] flag, else
# its name. Fails off the header row (the module's own header text), between columns or on one nothing sorts by.
fzx::_nav_clicked_sort() {
  local LC_ALL=C.UTF-8
  local _hrow _word="${FZF_CLICK_HEADER_WORD:-}" _col="${FZF_CLICK_HEADER_COLUMN:-0}" _left _right _list=() _n _f _a
  [[ "$_col" =~ ^[0-9]+$ ]] && ((_col > 0)) || return 1
  fzx::_nav_header_row _hrow || return 1
  # tabs as the spaces they show as
  _word="${_word//$'\t'/ }"
  _word="${_word#"${_word%%[![:space:]]*}"}" _word="${_word%"${_word##*[![:space:]]}"}"
  [[ -n "$_word" && "$_hrow" == *"$_word"* ]] || return 1
  [[ "${_hrow:_col - 1:1}" == [![:space:]] ]] || return 1
  _left="${_hrow:0:_col}" _right="${_hrow:_col}"
  _word="${_left##*[[:space:]]}${_right%%[[:space:]]*}"
  # the sorted column's arrow
  read -ra _list <<< "${FZX_SORTED_ARROWS-↑ ↓}"
  for _a in "${_list[@]}"; do _word="${_word%"$_a"}"; done
  fzx::comp_sort_names _list
  for _n in "${_list[@]}"; do
    _f=""
    fzx::comp_field sort "$_n" flags _f || :
    if [[ ",$_f," =~ ,column=([^,]+), ]]; then _f="+${BASH_REMATCH[1]}+"; else _f="+${_n^^}+"; fi
    [[ "$_f" == *"+$_word+"* ]] || continue
    printf -v "$1" '%s' "$_n"
    return 0
  done
  return 1
}

# fzx::nav_click: a click on the footer's component line: the mode, the toggle, or the next sort or scope. Of items
# with one name (a mode and a sort), the one at that place: as many of them as the line has before it
fzx::nav_click() {
  local LC_ALL=C.UTF-8
  local word="${FZF_CLICK_FOOTER_WORD:-}" col="${FZF_CLICK_FOOTER_COLUMN:-0}" line="" w nth=0 items=() m on=() toggle=""
  # a pill's ends, an icon
  word="${word//[^A-Za-z0-9_-]/}"
  [[ -n "$word" && "$col" =~ ^[0-9]+$ && "${FZF_CLICK_FOOTER_LINE:-1}" == 1 ]] || { printf 'ignore'; return 0; }
  fzx::require config opts components
  fzx::config_load "$FZX_MODULE_DIR" "$FZX_MODULE"
  fzx::comp_load_session
  fzx::session_modes
  fzx::session_mode FZX_MODE
  fzx::comp_current
  fzx::component_line line
  while [[ "$line" =~ $'\e['[0-9\;:]*m ]]; do line="${line//"${BASH_REMATCH[0]}"/}"; done
  line="${line:0:col}"
  # shellcheck disable=SC2206  # words
  on=(${line//[^A-Za-z0-9_-]/ })
  for w in "${on[@]}"; do [[ "$w" == "$word" ]] && nth=$((nth + 1)); done
  # the word's start is before the click, unless it is its last letter: the one clicked may be counted already
  [[ "${on[-1]:-}" == "$word" ]] && nth=$((nth - 1))
  ((${#FZX_MODES[@]} > 1)) && for m in "${FZX_MODES[@]}"; do [[ "$m" == "$word" ]] && items+=(mode); done
  on=()
  fzx::comp_toggle_names on
  for m in "${on[@]}"; do
    # as the footer names it (NAME:VALUE, less the colon the word lost)
    fzx::comp_toggle_label "$m" w
    [[ "${w/:/}" == "$word" ]] && items+=(toggle) && toggle="$m"
  done
  [[ "${FZX_SORT:-}" == "$word" ]] && items+=(sort)
  fzx::comp_has scope && [[ "${FZX_SCOPE:-}" == "$word" ]] && items+=(scope)
  case "${items[nth]:-}" in
    mode) if [[ "$word" == "$FZX_MODE" ]]; then printf 'ignore'; else fzx::nav_mode "$word"; fi ;;
    toggle) fzx::nav_toggle "$toggle" ;;
    sort) fzx::nav_sort next ;;
    scope) fzx::nav_scope next ;;
    *) printf 'ignore' ;;
  esac
}

# fzx::nav_sort <next|prev|click|name>
fzx::nav_sort() {
  local target="${1:-next}" names=() i n idx=0 sort clicked=""
  fzx::require config opts components
  fzx::comp_load_session
  fzx::session_modes
  fzx::session_mode FZX_MODE
  fzx::comp_current
  fzx::comp_sort_names names
  n="${#names[@]}"
  ((n > 0)) || return 0
  if [[ "$target" == click ]]; then
    # the arrows are config
    fzx::config_load "$FZX_MODULE_DIR" "$FZX_MODULE"
    fzx::_nav_clicked_sort clicked && [[ "$clicked" != "$FZX_SORT" ]] || return 0
    target="$clicked"
  fi
  # one sort in this mode: next and previous have nowhere to go
  ((n > 1)) || [[ "$target" != next && "$target" != prev ]] || return 0
  for ((i = 0; i < n; i++)); do
    [[ "${names[i]}" == "$FZX_SORT" ]] && idx="$i"
  done
  case "$target" in
    next) sort="${names[(idx + 1) % n]}" ;;
    prev) sort="${names[(idx - 1 + n) % n]}" ;;
    *)
      # a sort another mode has: nothing to do here
      if fzx::comp_field sort "$target" key _ && [[ " ${names[*]} " != *" $target "* ]]; then
        return 0
      fi
      if ! fzx::comp_field sort "$target" key _; then
        fzx::log error "unknown sort for $FZX_MODULE: $target"
        printf 'fzx: unknown sort: %s\n' "$target" >&2
        return 2
      fi
      sort="$target"
      ;;
  esac
  fzx::state_set sort "$sort"
  fzx::log info "sort $FZX_SORT -> $sort"
  _FZX_STAT=(sort - "$FZX_SORT>$sort" "$FZX_MODE")
  fzx::_nav_apply sort "$sort"
}

# fzx::nav <resume | restart | back | escape | placement [next|prev|popup-toggle|P] | goto [--ancestor] <module[:mode]> [module args...] | entry <module>#<n>>
# Saves the query, cursor position and a hand-hidden preview of the current session, then prints become()
# into the target.
fzx::nav() {
  local action="${1:-}"
  shift
  fzx::state_set query "${FZF_QUERY:-}"
  fzx::state_set pos "${FZF_POS:-1}"
  fzx::require layout && fzx::layout_save
  fzx::require snapshot && fzx::snap_marks

  case "$action" in
    resume)
      _FZX_STAT=(nav - resume)
      fzx::_nav_become "$FZX_SESSION"
      ;;
    restart)
      # resume with fresh data: the next load runs the source instead of serving the cache. An action ran on the marked
      # rows: they are done with
      rm -f -- "$FZX_SESSION_DIR/state/marks"
      fzx::state_set fresh 1
      _FZX_STAT=(nav - restart)
      fzx::_nav_become "$FZX_SESSION"
      ;;
    back) fzx::_nav_back ;;
    escape) fzx::_nav_back abort ;;
    placement) fzx::_nav_placement "$@" ;;
    relayout) fzx::_nav_relayout ;;
    # the old name of the placement key's action
    popout) fzx::_nav_placement next ;;
    goto) fzx::_nav_goto "$@" ;;
    menu) fzx::_nav_menu ;;
    entry) fzx::_nav_entry "$@" ;;
    *)
      fzx::log error "unknown nav action: $action"
      printf 'fzx: unknown nav action: %s\n' "$action" >&2
      return 2
      ;;
  esac
}

# fzx::_nav_become <sid> [mode]: become() into the session. This screen is left (or started again): its background
# job would only slow the next one. Actions that stay (a bell, nowhere to go) leave it running
fzx::_nav_become() {
  local cmd
  fzx::bg_stop
  printf -v cmd '%q --resume %q' "$FZX_BIN" "$1"
  [[ -n "${2:-}" ]] && printf -v cmd '%s -m %q' "$cmd" ":$2"
  printf 'become:%s' "$cmd"
}

# Resume the parent session; optional root action (Escape aborts, back rings the bell).
fzx::_nav_back() {
  local parent
  if fzx::meta_get parent parent && [[ -d "$FZX_SESSIONS_DIR/$parent/meta" ]]; then
    fzx::log info "nav back -> $parent"
    _FZX_STAT=(nav - back)
    fzx::_nav_become "$parent"
  else
    if [[ "${1:-bell}" == abort ]]; then
      _FZX_STAT=(nav - abort)
    else
      _FZX_STAT=(nav - back:none)
    fi
    # escape at a root ends the tree
    [[ "${1:-bell}" == abort ]] && fzx::bg_stop
    printf '%s' "${1:-bell}"
  fi
}

# fzx::_nav_menu: to the main menu: the one in the session's path, however deep (its place and query are
# kept), else a new one under this screen, so alt-left comes back here
fzx::_nav_menu() {
  local dir="$FZX_SESSION_DIR" sid="" module depth=0
  while [[ -d "$dir/meta" ]] && ((depth++ < 32)); do
    module=""
    fzx::_kv_get "$dir/meta/module" module || :
    if [[ "$module" == menu ]]; then
      fzx::log info "nav menu -> ${sid:-$FZX_SESSION}"
      _FZX_STAT=(nav - menu)
      fzx::_nav_become "${sid:-$FZX_SESSION}"
      return
    fi
    fzx::_kv_get "$dir/meta/parent" sid || break
    dir="$FZX_SESSIONS_DIR/$sid"
  done
  fzx::_nav_goto menu
}

# fzx::_nav_placement [next|prev|popup-toggle|PLACEMENT]: move the session tree to the next placement of
# FZX_PLACEMENTS that can run here; popup-toggle goes from a popup to inline and from anywhere else to the
# first popup entry of FZX_PLACEMENTS (else a plain popup). Between inline and popup the current screen restarts through become() (every launch
# asks for the popup again). Into or out of a split pane fzf cannot move by itself: the fzf on screen
# aborts with state/relaunch on the root, and the owner launches the screen again in the new placement.
fzx::_nav_placement() {
  local target="${1:-next}" root root_dir current="" avail=() p i n idx=-1 next=""
  fzx::require config run
  fzx::config_load "$FZX_MODULE_DIR" "$FZX_MODULE"
  fzx::meta_get root root || root="$FZX_SESSION"
  root_dir="$FZX_SESSIONS_DIR/$root"
  fzx::_kv_get "$root_dir/state/placement" current || current=inline
  for p in "${FZX_PLACEMENTS[@]}"; do
    # a module whose plain popup fits its rows already (FZX_POPUP_FIT=1) has no fit of its own to go to
    [[ "$p" == fit && "${FZX_POPUP_FIT:-0}" == 1 ]] && continue
    fzx::placement_ok "$p" && avail+=("$p")
  done
  n="${#avail[@]}"
  for ((i = 0; i < n; i++)); do
    [[ "${avail[i]}" == "$current" ]] && idx="$i"
  done
  case "$target" in
    next) ((n)) && next="${avail[(idx + 1) % n]}" ;;
    prev) ((n)) && next="${avail[(idx - 1 + n) % n]}" ;;
    popup-toggle)
      if [[ "$current" == popup || "$current" == popup:* || "$current" == fit ]]; then
        next=inline
      else
        for p in "${avail[@]}"; do
          [[ "$p" == popup || "$p" == popup:* || "$p" == fit ]] && { next="$p"; break; }
        done
        [[ -z "$next" ]] && fzx::placement_ok popup && next=popup
      fi
      ;;
    *) fzx::placement_ok "$target" && next="$target" ;;
  esac
  if [[ -z "$next" || "$next" == "$current" ]]; then
    fzx::log info "nav placement: nowhere to go from $current (FZX_PLACEMENTS: ${FZX_PLACEMENTS[*]})"
    _FZX_STAT=(nav - placement:none)
    printf 'bell'
    return 0
  fi
  if [[ "$next" == inline ]]; then rm -f -- "$root_dir/state/placement"; else fzx::_kv_set "$root_dir/state/placement" "$next"; fi
  fzx::log info "nav placement: $current -> $next"
  _FZX_STAT=(nav - "placement:$next")
  if fzx::placement_pane "$current" || fzx::placement_pane "$next"; then
    fzx::_kv_set "$root_dir/state/relaunch" 1
    fzx::bg_stop
    printf 'abort'
  else
    fzx::_nav_become "$FZX_SESSION"
  fi
}

# fzx::_nav_relayout: the window was resized (fzx::resized sends this to the fzf on screen), or a fit popup's
# source has been measured (fzx::fit_measured). A popup whose
# geometry (spec and window size, fzx::popup_geometry) differs from the one it was launched with restarts
# in place through become(), so it is opened again at the size the window now calls for; a float's pane is
# resized and moved instead (fzx::float_follow), fzf staying as it is; anything else prints nothing.
fzx::_nav_relayout() {
  local p spec geo="" old=""
  fzx::require config run
  fzx::config_load "$FZX_MODULE_DIR" "$FZX_MODULE"
  fzx::placement p
  case "$p" in
    popup | fit)
      local fit=0
      [[ "$p" == fit || "${FZX_POPUP_FIT:-0}" == 1 ]] && fit=1
      if ((fit)); then
        fzx::require fit
        # the view's key (mode, toggles, sort) names the measurement
        fzx::_cb_mode
        fzx::fit_opts spec || fzx::popup_opts popup spec
      else
        fzx::popup_opts popup spec
      fi
      ;;
    popup:*) spec="${p#popup:}" ;;
    float | float:*)
      # a floating tmux pane can be resized and moved: no restart
      if [[ "$p" == float ]]; then fzx::popup_opts float spec; else spec="${p#float:}"; fi
      fzx::float_follow "$spec" && _FZX_STAT=(nav - relayout)
      return 0
      ;;
    *) return 0 ;;
  esac
  fzx::popup_geometry "$spec" geo || return 0
  fzx::state_get popup_geometry old || :
  [[ "$geo" == "$old" ]] && return 0
  fzx::log info "nav relayout: popup ${old:-?} -> $geo"
  _FZX_STAT=(nav - relayout)
  fzx::_nav_become "$FZX_SESSION"
}

# go to an entry of a module's manifest by its id (fzx::menu_entry_id; what the menu opens)
fzx::_nav_entry() {
  local id="${1:-}" module n dir
  # a group header in the menu: move on to the entry under it
  if [[ "$id" == @* ]]; then
    printf 'down'
    return 0
  fi
  module="${id%%#*}"
  if [[ "$id" != *#* ]] || ! dir="$(fzx::module_find "$module")"; then
    fzx::log error "nav entry: bad entry id: $id"
    printf 'fzx: bad entry id: %s\n' "$id" >&2
    return 2
  fi
  fzx::require menu
  if ! fzx::menu_entries "$module" "$dir" 2>> "$FZX_LOG_FILE" || ! fzx::menu_entry_find n "$module" "$id"; then
    fzx::log error "nav entry: no entry $id"
    printf 'fzx: no entry %s\n' "$id" >&2
    return 2
  fi
  fzx::menu_entry_args "$n"
  fzx::_nav_goto "${FZX_ENTRY_TARGETS[n]}" "${FZX_ARGS[@]}"
}

# go to a child session for <module> with these args, reusing it when one already exists
# fzx::_nav_ancestor <module> <var> [module args...]: the nearest session above this one running <module> with
# these args (its goto_args when it recorded them, see fzx::session_goto_args), into <var>; false for none
fzx::_nav_ancestor() {
  local _module="$1" _var="$2" _dir="$FZX_SESSION_DIR" _sid _m _depth=0 _args
  shift 2
  while fzx::_kv_get "$_dir/meta/parent" _sid && ((_depth++ < 32)); do
    _dir="$FZX_SESSIONS_DIR/$_sid"
    [[ -d "$_dir/meta" ]] || return 1
    _m=""
    fzx::_kv_get "$_dir/meta/module" _m || :
    [[ "$_m" == "$_module" ]] || continue
    _args="$_dir/meta/goto_args"
    [[ -e "$_args" ]] || _args="$_dir/meta/args"
    if (($#)); then
      cmp -s -- "$_args" <(printf '%s\0' "$@") || continue
    else
      [[ ! -s "$_args" ]] || continue
    fi
    printf -v "$_var" '%s' "$_sid"
    return 0
  done
  return 1
}

# fzx::_nav_goto [--ancestor] <module[:mode]> [module args...]: to the child session for these args, made on
# first use. --ancestor: to a session above this one with the same module and args when there is one (files'
# alt-up into a directory the tree came down through), so a walk up and down does not stack new sessions.
fzx::_nav_goto() {
  local ancestor=0
  [[ "${1:-}" == --ancestor ]] && { ancestor=1; shift; }
  local target="${1:-}" module mode="" dir key child="" parent="$FZX_SESSION" args
  shift
  args=("$@")
  fzx::moved target args
  set -- "${args[@]}"
  module="${target%%:*}"
  [[ "$target" == *:* ]] && mode="${target#*:}"
  if ! dir="$(fzx::module_find "$module")"; then
    fzx::log error "nav goto: module not found: $module"
    printf 'fzx: module not found: %s\n' "$module" >&2
    return 2
  fi

  # a module's modes are views of one session (the menu's ps and ps:tree share it), but a hidden mode's
  # session has that mode alone: it is a screen of its own (a repository's hub, files and runs, the same args)
  local keyed="$module"
  # in a subshell: this screen's own table and arguments stay
  # shellcheck disable=SC2030,SC2034  # read by fzx::comp_load
  if [[ -n "$mode" ]] && (fzx::require components && FZX_MODULE_DIR="$dir" FZX_MODULE="$module" FZX_ARGS=("$@") &&
    fzx::comp_load "$dir" "$module" 2> /dev/null && [[ " ${FZX_MODES_HIDDEN[*]} " == *" $mode "* ]]); then
    keyed="$target"
  fi
  if ((ancestor)) && [[ "$keyed" == "$module" ]] && fzx::_nav_ancestor "$module" child "$@"; then
    fzx::log_args "$@"
    fzx::log info "nav goto $target $FZX_LOGGED -> ancestor $child"
    _FZX_STAT=(nav - "goto:$target")
    fzx::_nav_become "$child" "$mode"
    return
  fi
  key="$(printf '%s\0' "$keyed" "$@" | md5sum)"
  key="${key%% *}"
  local index="$FZX_SESSION_DIR/children/$key"
  if fzx::_kv_get "$index" child && [[ -d "$FZX_SESSIONS_DIR/$child/meta" ]]; then
    fzx::log_args "$@"
    fzx::log info "nav goto $target $FZX_LOGGED -> existing $child"
  else
    fzx::session_create_child "$module" "$dir" "$@" || return 1
    child="$FZX_SESSION"
    fzx::_kv_set "$index" "$child"
    # the stats row and log belong to the session the user navigated from
    fzx::session_attach "$parent"
  fi
  # the actions menu's actions run from the menu's own fzf: what this one had typed and selected
  if [[ "$module" == actions ]]; then
    fzx::_kv_set "$FZX_SESSIONS_DIR/$child/state/parent_select" "${FZF_SELECT_COUNT:-0}"
    fzx::_kv_set "$FZX_SESSIONS_DIR/$child/state/parent_query" "${FZF_QUERY:-}"
  fi
  _FZX_STAT=(nav - "goto:$target")
  fzx::_nav_become "$child" "$mode"
}
