#!/usr/bin/env bash
# opts: build the fzf argument array (FZX_OPTS) from config, core bindings and the module hook.

# fzx::cb <verb> [args / fzf placeholders...]: shell command string for a bind or preview.
# Under fzx it routes through `fzx _cb`; standalone it calls the module scripts directly, and the
# session-only verbs (mode, nav) are unavailable.
# Arguments are appended unquoted so fzf can substitute placeholders ({1}, {+1}, {q}).
fzx::cb() {
  local _out
  fzx::cb_to _out "$@" || return
  printf '%s' "$_out"
}

# fzx::cb_to <var> <verb> [args...]: fzx::cb into a variable, without the subshell of $(fzx::cb ...): a launch binds
# dozens of keys
fzx::cb_to() {
  local _cb_var="$1" verb="$2" cmd
  shift 2
  if [[ -n "${FZX_STANDALONE:-}" ]]; then
    case "$verb" in
      load | source | search) printf -v cmd '%q ' "$FZX_MODULE_DIR/source.sh" "${FZX_ARGS[@]}" ;;
      preview) printf -v cmd '%q ' "$FZX_MODULE_DIR/preview.sh" ;;
      action) printf -v cmd '%q ' "$FZX_MODULE_DIR/actions.sh" ;;
      *)
        printf 'fzx: callback verb not available standalone: %s\n' "$verb" >&2
        return 1
        ;;
    esac
  else
    printf -v cmd '%q _cb %s ' "$FZX_BIN" "$verb"
  fi
  cmd+="$*"
  printf -v "$_cb_var" '%s' "${cmd% }"
}

# fzx::prompt <loaded|loading> <var>: FZX_PROMPT / FZX_PROMPT_LOADING with the icon colored for that
# state; empty when the prompt is blank (fzf's own prompt is kept and no prompt actions are bound). The
# icon is the current mode's (FZX_ICON_MODES[$FZX_MODE]) when it has one, else FZX_ICON; a blank FZX_ICON
# keeps the prompt without one, mode icons included.
fzx::prompt() {
  local _t _c _icon="" _glyph="${FZX_ICON:-}"
  if [[ "$1" == loading ]]; then _t="${FZX_PROMPT_LOADING:-$FZX_PROMPT}" _c="${FZX_COLORS[prompt_loading]:-}"
  else _t="${FZX_PROMPT:-}" _c="${FZX_COLORS[prompt_loaded]:-}"; fi
  fzx::_has_mode_icons && [[ -n "$_glyph" && -n "${FZX_MODE:-}" ]] && _glyph="${FZX_ICON_MODES[$FZX_MODE]:-$_glyph}"
  [[ -n "$_glyph" ]] && _icon=$'\e['"${_c}m$_glyph"$'\e[0m'
  _t="${_t//\{icon\}/$_icon}"
  # ")" would end change-prompt(...) early
  _t="${_t//)/}"
  [[ "$_t" =~ [^[:space:]] ]] || _t=""
  # no side border (FZX_BORDERLESS): a column between the window's edge and the prompt
  [[ -n "$_t" && "${FZX_BORDERLESS:-}" == 1 ]] && _t=" $_t"
  printf -v "$2" '%s' "$_t"
}

# fzx::_has_mode_icons: the module gives some of its modes an icon of their own (FZX_ICON_MODES)
fzx::_has_mode_icons() {
  [[ "$(declare -p FZX_ICON_MODES 2> /dev/null)" == "declare -A"* ]] && ((${#FZX_ICON_MODES[@]}))
}

# fzx::_prompt_binds <loaded prompt>: what load switches the prompt to. With mode icons and a session, the
# loaded prompt of every mode goes into meta/prompt.<mode> and load asks `fzx _cb prompt` for the current
# one (an in-place mode switch cannot change a load bind); otherwise a fixed change-prompt.
fzx::_prompt_binds() {
  local _m _p _mode="${FZX_MODE:-}"
  [[ -n "$1" ]] || return 0
  if fzx::in_session && fzx::_has_mode_icons && ((${#FZX_MODES[@]} > 1)); then
    for _m in "${FZX_MODES[@]}"; do
      FZX_MODE="$_m"
      fzx::prompt loaded _p
      fzx::meta_set "prompt.$_m" "$_p"
    done
    FZX_MODE="$_mode"
    fzx::cb_to _FZX_CB prompt
    FZX_OPTS+=(--bind "load:transform-prompt:$_FZX_CB")
  else
    FZX_OPTS+=(--bind "load:change-prompt($1)")
  fi
}

# fzx::_preview2_opts: a module whose opts gave a --preview2 (usually "$(fzx::cb preview2 ...)": <module>::preview2 in
# preview.sh) gets its window, hidden at every launch, and the key that shows it. fzf shows it only beside a preview,
# so the key shows that one too
fzx::_preview2_opts() {
  local _o _has=0
  for _o in "${FZX_OPTS[@]}"; do [[ "$_o" == --preview2 || "$_o" == --preview2=* ]] && _has=1; done
  ((_has)) || return 0
  FZX_OPTS+=("--preview2-window=${FZX_PREVIEW2_WINDOW:+$FZX_PREVIEW2_WINDOW,}hidden")
  [[ -n "${FZX_KEYS[preview2]:-}" ]] || return 0
  # shellcheck disable=SC2016  # expanded by the bash fzf runs
  fzx::bind "${FZX_KEYS[preview2]}" \
    'transform([[ -n "${FZF_PREVIEW_COLUMNS:-}" ]] && echo toggle-preview2 || echo show-preview+show-preview2)' \
    "the second preview, and back"
}

# fzx::action_arg <action> <text> [var]: action(text) with a delimiter pair fzf accepts that the text does
# not close, into var when given, else printed; fails when the text holds every closing delimiter
fzx::action_arg() {
  local _d _out
  for _d in '()' '[]' '{}' '<>' '~~' '!!' '@@' '##' '$$' '%%' '^^' '&&' '**' ';;' '//' '||'; do
    [[ "$2" == *"${_d:1:1}"* ]] && continue
    _out="$1${_d:0:1}$2${_d:1:1}"
    if [[ -n "${3:-}" ]]; then printf -v "$3" '%s' "$_out"; else printf '%s' "$_out"; fi
    return 0
  done
  return 1
}

# fzx::id_nth <var>: the fields naming an item in this mode (FZX_ID_NTHS[mode], else FZX_ID_NTH), empty for none
fzx::id_nth() {
  local _m="${FZX_MODE:-}"
  printf -v "$1" '%s' "${FZX_ID_NTH:-}"
  [[ -n "$_m" && -n "${FZX_ID_NTHS[$_m]+set}" ]] && printf -v "$1" '%s' "${FZX_ID_NTHS[$_m]}"
  return 0
}

# fzx::reload_action <command> <var> [moved|""] [keep|bind]: reload(command), switching the prompt to its loading form first
# (the load event switches it back). A module that names its items (fzx::id_nth) keeps the cursor on the item it
# is on, except on the first row, which stays the first; "moved" does not (another list, or another place in it).
# fzf takes no typing until it has found the item again or read everything (esc ends the wait; where esc goes back, it goes back), and an item that is
# gone leaves the cursor on its row.
# "keep" (and "bind", for a binding made at launch) keeps the marked items marked, with reload-sync, which also keeps
# the old rows until the new list is read: only while some are marked. An action's reload does not: what it was done to
# would stay marked for the next one.
fzx::reload_action() {
  local _p _id="" _track="" _sync="" _cmd
  fzx::prompt loading _p
  [[ "${3:-}" == moved ]] || fzx::id_nth _id
  # shellcheck disable=SC2016  # expanded by the bash fzf runs
  [[ -n "$_id" ]] && _track='transform([[ ${FZF_POS:-1} -gt 1 ]] && echo track-current)+'
  if [[ -n "$_id" && "${4:-}" == bind ]]; then
    printf -v _cmd '%q' "($1)"
    # shellcheck disable=SC2016  # as above
    printf -v "$2" '%s%stransform(s=; [[ ${FZF_SELECT_COUNT:-0} -gt 0 ]] && s=-sync; echo "reload$s"%s)' "$_track" \
      "${_p:+change-prompt($_p)+}" "$_cmd"
    return
  fi
  [[ -n "$_id" && "${4:-}" == keep && "${FZF_SELECT_COUNT:-0}" -gt 0 ]] && _sync=-sync
  printf -v "$2" '%s%sreload%s(%s)' "$_track" "${_p:+change-prompt($_p)+}" "$_sync" "$1"
}

# fzx::_trace_binds: FZX_TRACE events log through a bg-transform callback, appended to the event's own
# binding with fzf's "event:+action" form
FZX_TRACE_EVENTS=(start load resize result result-final focus change one zero multi jump backward-eof)
# fzf's events that are not keys: bound like keys, but no key a person presses (the f1 page leaves them out)
FZX_EVENTS=("${FZX_TRACE_EVENTS[@]}" jump-cancel click-header click-footer)
fzx::_trace_binds() {
  local events=() ev
  [[ -n "${FZX_TRACE:-}" ]] && fzx::in_session || return 0
  if [[ "$FZX_TRACE" == all ]]; then events=("${FZX_TRACE_EVENTS[@]}"); else IFS=', ' read -ra events <<< "$FZX_TRACE"; fi
  for ev in "${events[@]}"; do
    [[ " ${FZX_TRACE_EVENTS[*]} " == *" $ev "* ]] || { fzx::log warn "FZX_TRACE: unknown event $ev"; continue; }
    fzx::cb_to _FZX_CB trace "$ev"
    FZX_OPTS+=(--bind "$ev:+bg-transform:$_FZX_CB")
  done
}

# fzx::_layout_binds: FZX_PREVIEW_LAYOUTS into the session meta (the layout callback reads it there) and
# the start/resize callbacks that apply it; invalid entries are logged and skipped
fzx::_layout_binds() {
  local e valid=() joined wrap=0
  if fzx::in_session; then
    # the last of the preview window's options that say: fzfrc (FZF_DEFAULT_OPTS_FILE), FZF_DEFAULT_OPTS, then ours
    local file_opts=""
    [[ -n "${FZF_DEFAULT_OPTS_FILE:-}" && -r "$FZF_DEFAULT_OPTS_FILE" ]] &&
      file_opts="$(grep -v '^[[:space:]]*#' -- "$FZF_DEFAULT_OPTS_FILE" | tr '\n' ' ')"
    # (a value may be quoted there: --preview-window="nowrap,hidden")
    local on_re='[=,:"'"'"']wrap(-word)?([,"'"'"'[:space:]]|$)' off_re='[=,:"'"'"']nowrap([,"'"'"'[:space:]]|$)'
    for e in "$file_opts" "${FZF_DEFAULT_OPTS:-}" "${FZX_OPTS[@]}"; do
      [[ "$e" == *--preview-window* ]] || continue
      [[ "$e" =~ $on_re ]] && wrap=1
      [[ "$e" =~ $off_re ]] && wrap=0
    done
    fzx::meta_set preview_wrap "$wrap"
    [[ -e "$FZX_SESSION_DIR/state/preview_wrap" ]] && rm -f -- "$FZX_SESSION_DIR/state/preview_wrap"
  fi
  fzx::in_session && ((${#FZX_PREVIEW_LAYOUTS[@]})) || return 0
  for e in "${FZX_PREVIEW_LAYOUTS[@]}"; do
    if [[ "$e" =~ ^[0-9]+: && "$e" != *$'\t'* ]]; then valid+=("$e"); else fzx::log warn "FZX_PREVIEW_LAYOUTS: bad entry ${e@Q} (want MINCOLS:SPEC)"; fi
  done
  ((${#valid[@]})) || return 0
  printf -v joined '%s\t' "${valid[@]}"
  fzx::meta_set preview_layouts "${joined%$'\t'}"
  FZX_OPTS+=(
    --bind "start:+transform:$(fzx::cb layout start)"
    --bind "resize:+transform:$(fzx::cb layout resize)"
  )
  # a preview that takes what the list leaves, after each result
  if [[ "${valid[*]} " == *"~ "* ]]; then
    fzx::meta_set preview_fit_rows "${FZX_PREVIEW_FIT_ROWS:-8}"
    fzx::cb_to _FZX_CB layout fit
    FZX_OPTS+=(--bind "result:+bg-transform:$_FZX_CB")
  fi
}

# fzx::component_style <var>: FZX_COMPONENT_STYLE, else the older FZX_HEADER_STYLE, else minimal; bubble
# is round's older name
fzx::component_style() {
  local _s="${FZX_COMPONENT_STYLE:-${FZX_HEADER_STYLE:-minimal}}"
  [[ "$_s" == bubble ]] && _s=round
  printf -v "$1" '%s' "$_s"
}

# fzx::component_line <var>: modes (when there is more than one), toggles, the sort key and the search scope as one line in
# the component style, active ones highlighted; empty when the module has none of them or the style is none
# (locals _-prefixed: they would shadow the caller's variable)
fzx::component_line() {
  local _items=() _m _k _n _line="" _style _on="" _off="" _sort
  fzx::component_style _style
  [[ "$_style" == none ]] && { printf -v "$1" '%s' ""; return; }
  # the sort always carries its icon (lib/icons.sh; FZX_ICONS=none: ↓); toggles an on/off marker only in
  # the icon style, FZX_TOGGLE_ICONS picks it: switch (the icon set's) or dot
  fzx::require icons
  fzx::icon sort _sort
  if [[ "$_style" == icon && "${FZX_ICONS:-nerd}" != none ]]; then
    if [[ "${FZX_TOGGLE_ICONS:-switch}" == dot ]]; then _on="●" _off="○"
    else
      fzx::icon toggle_on _on
      fzx::icon toggle_off _off
    fi
  fi
  # items as "group<TAB>state<TAB>kind<TAB>text"; state is on or off
  if ((${#FZX_MODES[@]} > 1)); then
    for _m in "${FZX_MODES[@]}"; do
      if [[ "$_m" == "$FZX_MODE" ]]; then _items+=($'1\ton\tmode\t'"$_m"); else _items+=($'1\toff\tmode\t'"$_m"); fi
    done
  fi
  # the toggles this mode has (a row scoped to other modes does nothing here)
  local _toggles=() _val
  fzx::comp_toggle_names _toggles
  for _n in "${_toggles[@]}"; do
    fzx::comp_toggle_label "$_n" _val
    if fzx::comp_on "$_n"; then _items+=($'2\ton\ttoggle\t'"${_on:+$_on }$_val"); else _items+=($'2\toff\ttoggle\t'"${_off:+$_off }$_n"); fi
  done
  [[ -n "${FZX_SORT:-}" ]] && _items+=($'3\ton\tsort\t'"${_sort:-↓} $FZX_SORT")
  # the columns the query matches, where there is a choice
  local _scopes=() _scope=""
  fzx::comp_has scope && fzx::comp_scope_names _scopes
  if ((${#_scopes[@]} > 1)); then
    fzx::icon scope _scope
    _items+=($'4\ton\tscope\t'"${_scope:-/} $FZX_SCOPE")
  fi
  ((${#_items[@]})) || { printf -v "$1" '%s' ""; return; }
  case "$_style" in
    round | triangle) fzx::_component_pills _line "$_style" "${_items[@]}" ;;
    *) fzx::_component_minimal _line "${_items[@]}" ;;
  esac
  printf -v "$1" '%s' "$_line"
}

# minimal: colored text per kind, groups separated by a dim bar
fzx::_component_minimal() {
  local _out="" _prev="" _it _g _s _k _t _c _r=$'\e[0m'
  local _var="$1"
  shift
  for _it in "$@"; do
    IFS=$'\t' read -r _g _s _k _t <<< "$_it"
    case "$_k:$_s" in
      mode:on) _c="${FZX_COLORS[mode_active]}" ;;
      toggle:on) _c="${FZX_COLORS[toggle_on]}" ;;
      toggle:off) _c="${FZX_COLORS[toggle_off]}" ;;
      sort:* | scope:*) _c="${FZX_COLORS[sort]}" ;;
      *) _c="${FZX_COLORS[mode_inactive]}" ;;
    esac
    if [[ -z "$_prev" ]]; then :
    elif [[ "$_g" != "$_prev" ]]; then _out+=$'\e['"${FZX_COLORS[mode_inactive]}m  |  $_r"
    else _out+="  "; fi
    _out+=$'\e['"${_c}m$_t$_r"
    _prev="$_g"
  done
  printf -v "$_var" '%s' "$_out"
}

# round: each item a rounded pill; triangle: one powerline, an arrow between items. Colors from
# FZX_COLORS[pill_on|pill_off] (background) and [pill_on_fg|pill_off_fg] (text), 256-color numbers.
fzx::_component_pills() {
  local _var="$1" _style="$2" _out="" _prev="" _it _g _s _k _t _bg _fg _pbg="" _r=$'\e[0m'
  local _left=$'' _right=$'' _arrow=$''
  shift 2
  for _it in "$@"; do
    IFS=$'\t' read -r _g _s _k _t <<< "$_it"
    _bg="${FZX_COLORS[pill_$_s]}" _fg="${FZX_COLORS[pill_${_s}_fg]}"
    if [[ "$_style" == round ]]; then
      if [[ -z "$_prev" ]]; then :; elif [[ "$_g" != "$_prev" ]]; then _out+="   "; else _out+=" "; fi
      _out+=$'\e[38;5;'"${_bg}m$_left"$'\e[48;5;'"$_bg;38;5;${_fg}m$_t$_r"$'\e[38;5;'"${_bg}m$_right$_r"
    else
      # the arrow takes the previous item's background as its color, over this item's background
      [[ -n "$_pbg" ]] && _out+=$'\e[38;5;'"$_pbg;48;5;${_bg}m$_arrow"
      _out+=$'\e[48;5;'"$_bg;38;5;${_fg}m $_t "
      _pbg="$_bg"
    fi
    _prev="$_g"
  done
  [[ "$_style" == triangle ]] && _out+="$_r"$'\e[38;5;'"${_pbg}m$_arrow$_r"
  printf -v "$_var" '%s' "$_out"
}

# fzx::bind <key[,key...]> <action> <description>: add a key binding and record it for the help key (f1).
# Several keys (FZX_KEYS[back]="alt-left,ctrl-bspace") share the action; each is recorded and checked on
# its own. Bindings made while the module's opts hook runs are listed as the module's, the rest as fzx's.
# A module's binding on a key in FZX_RESERVED_KEYS is skipped (the other keys of the list are bound).
fzx::bind() {
  local _e _k _keys=() _ok=() _all
  fzx::split_keys "$1" _keys
  # one match over every entry; the loop below only on a hit
  local IFS=$'\n'
  _all=$'\n'"${FZX_HELP[*]}"$'\n'
  unset IFS
  for _k in "${_keys[@]}"; do
    [[ -n "$_k" ]] || continue
    if [[ "${_FZX_BIND_SCOPE:-fzx}" != fzx && " ${FZX_RESERVED_KEYS[*]} " == *" $_k "* ]]; then
      fzx::log warn "key $_k is reserved (FZX_RESERVED_KEYS); not bound for ${_FZX_BIND_SCOPE}: $3"
      continue
    fi
    if [[ "$_all" == *$'\t'"$_k"$'\t'* ]]; then
      for _e in "${FZX_HELP[@]}"; do
        [[ "$_e" == *$'\t'"$_k"$'\t'* ]] &&
          fzx::log warn "key $_k is bound twice (${_e##*$'\t'} / $3); the later binding wins"
      done
    fi
    _ok+=("$_k")
  done
  # a --bind per key: fzf's own key lists cannot hold the comma key (alt-,)
  for _k in "${_ok[@]}"; do
    FZX_OPTS+=(--bind "$_k:$2")
    FZX_HELP+=("${_FZX_BIND_SCOPE:-fzx}"$'\t'"$_k"$'\t'"$3")
  done
}

# fzx::key_hints <var>: "key description" pairs of the module's bindings, for a header
fzx::key_hints() {
  local _entry _scope _key _desc _hints=""
  for _entry in "${FZX_HELP[@]}"; do
    IFS=$'\t' read -r _scope _key _desc <<< "$_entry"
    [[ "$_scope" == fzx ]] && continue
    _hints+="${_hints:+  }$_key $_desc"
  done
  printf -v "$1" '%s' "$_hints"
}

# the help key: `fzx keys --toggle` with every recorded binding and component row as arguments answers
# show-preview and the page (lib/keys.sh draws it), or the grid when pressed again; no session needed, so
# help works standalone as well
fzx::_help_bind() {
  local module="$1"
  local entry args=("m:$module") seen=" " i key keys _k _n _key _desc _fl
  for entry in "${FZX_HELP[@]}"; do
    args+=("k:$entry")
    key="${entry#*$'\t'}"
    seen+="${key%%$'\t'*} "
  done
  # keys bound with a plain --bind (no fzx::bind, so no description) are the module's own
  for ((i = 1; i < ${#FZX_OPTS[@]}; i++)); do
    [[ "${FZX_OPTS[i - 1]}" == --bind ]] || continue
    local bkeys=()
    fzx::split_keys "${FZX_OPTS[i]%%:*}" bkeys
    for key in "${bkeys[@]}"; do
      [[ " ${FZX_EVENTS[*]} " == *" $key "* || "$seen" == *" $key "* ]] && continue
      args+=("k:$module"$'\t'"$key"$'\t')
      seen+="$key "
    done
  done
  while IFS=$'\t' read -r _k _n _key _desc _fl; do
    args+=("c:$_k"$'\t'"$_n"$'\t'"$_key"$'\t'"${_desc#-}")
  done < <(fzx::comp_rows mode 2> /dev/null; fzx::comp_rows toggle 2> /dev/null; fzx::comp_rows sort 2> /dev/null
    fzx::comp_rows scope 2> /dev/null
    fzx::comp_rows action 2> /dev/null)
  # pressed again while the page shows, the grid (`fzx keys --toggle` picks; lib/keys.sh)
  printf -v keys '%q ' "$FZX_BIN" keys --toggle "s:${FZX_KEY_STYLE:-full}" "${args[@]}"
  # a --bind per key, empty entries skipped: an empty FZX_KEYS[help] or a comma key (alt-,) in a key list would
  # make fzf refuse the whole command line
  local hks=() hk
  fzx::split_keys "${FZX_KEYS[help]:-}" hks
  for hk in "${hks[@]}"; do
    [[ -n "$hk" ]] && FZX_OPTS+=(--bind "$hk:transform:$keys")
  done
}

# fzx::_taken_keys <var>: " key key ... " of every component row's keys and every FZX_KEYS value
fzx::_taken_keys() {
  local _row _k _n _key _rest _keys=() _all=" " _x
  for _row in "${FZX_COMP[@]}"; do
    IFS=$'\t' read -r _k _n _key _rest <<< "$_row"
    [[ -n "$_key" && "$_key" != - ]] || continue
    fzx::split_keys "$_key" _keys
    for _x in "${_keys[@]}"; do _all+="$_x "; done
  done
  for _key in "${FZX_KEYS[@]}"; do
    fzx::split_keys "$_key" _keys
    for _x in "${_keys[@]}"; do _all+="$_x "; done
  done
  printf -v "$1" '%s' "$_all"
}

# fzx::opts_build <module>; expects config loaded, module.sh sourced, FZX_MODES and FZX_MODE set
# fzx::title_paint <var> <module:mode>...: the border title of a path of screens, the last one the current:
# FZX_COLORS[title] for where it came from and the separator (FZX_ICONS' breadcrumb, else ">"),
# FZX_COLORS[title_current] for the current one. Empty colors leave fzf's label color alone.
fzx::title_paint() {
  local __tp_var="$1" __tp_sep="" __tp_out="" __tp_c __tp_n=$# __tp_i=1 __tp_r=$'\e[0m'
  shift
  fzx::require icons
  fzx::icon breadcrumb __tp_sep
  [[ -n "$__tp_sep" ]] || __tp_sep=">"
  local __tp_from="${FZX_COLORS[title]:-}" __tp_cur="${FZX_COLORS[title_current]:-}"
  [[ -n "${NO_COLOR:+x}" ]] && __tp_from="" __tp_cur=""
  [[ -n "$__tp_from" ]] && __tp_from=$'\e['"${__tp_from}m"
  [[ -n "$__tp_cur" ]] && __tp_cur=$'\e['"${__tp_cur}m"
  [[ -n "$__tp_from$__tp_cur" ]] || __tp_r=""
  for __tp_c; do
    __tp_i=$((__tp_i + 1))
    if ((__tp_i == __tp_n)); then
      __tp_out+="$__tp_cur$__tp_c$__tp_r"
    else
      __tp_out+="$__tp_from$__tp_c $__tp_sep $__tp_r"
    fi
  done
  printf -v "$__tp_var" '%s' "$__tp_out"
}

# fzx::session_title <var>: the session's path as the border title
fzx::session_title() {
  local _plain _parts=() _p
  fzx::session_label _plain
  while [[ "$_plain" == *" > "* ]]; do
    _parts+=("${_plain%% > *}")
    _plain="${_plain#* > }"
  done
  _parts+=("$_plain")
  fzx::title_paint "$1" "${_parts[@]}"
  # --loop and --to's marks (lib/output.sh: fzx::output_title), as the screen's launch worked them out
  local _marks=""
  fzx::meta_get title_marks _marks 2> /dev/null && [[ -n "$_marks" ]] && printf -v "$1" '%s%s' "${!1}" "$_marks"
  return 0
}

# fzx::_freeze_opts: --freeze-left, unless the module sets it. Where the display is a single field of
# --with-nth (id<TAB>display), the source's rows get it split (fzx::freeze_rows, recorded in meta/freeze):
# --with-nth=K,-1 shows the frozen part and the rest; --tabstop=1 makes the tab between them take the place of
# the space it replaced. Nothing moves in fields the bindings read. Multi-line items (--read0) and sessionless
# runs, whose rows do not pass through the callbacks, keep their fields.
fzx::_freeze_opts() {
  local _n="${FZX_FREEZE_LEFT:-1}" _i _at=-1 _k=""
  fzx::in_session && fzx::meta_set freeze ""
  [[ "$_n" != 0 ]] || return 0
  [[ " ${FZX_OPTS[*]} " == *" --freeze-left="* ]] || FZX_OPTS+=("--freeze-left=$_n")
  fzx::in_session && [[ "${FZX_READ0:-0}" != 1 ]] || return 0
  for ((_i = 0; _i < ${#FZX_OPTS[@]}; _i++)); do
    [[ "${FZX_OPTS[_i]}" =~ ^--with-nth=([0-9]+)(,[0-9,]+)?$ ]] && _at="$_i" _k="${BASH_REMATCH[1]}"
  done
  ((_at >= 0)) || return 0
  FZX_OPTS[_at]="--with-nth=$_k,-1${FZX_OPTS[_at]#--with-nth=$_k}"
  [[ " ${FZX_OPTS[*]} " == *" --tabstop="* ]] || FZX_OPTS+=(--tabstop=1)
  # a search limited to the display (the menu's) covers both parts of it
  for ((_i = 0; _i < ${#FZX_OPTS[@]}; _i++)); do
    [[ "${FZX_OPTS[_i]}" == --nth=1 ]] && FZX_OPTS[_i]=--nth=1,2
  done
  fzx::meta_set freeze "$_k"
}

# fzx::_mode_titles <module>: the module's <module>::mode_titles hook fills FZX_MODE_TITLES[mode]: what the border
# title says for the mode instead of its name (todos: the project's for here). Kept in meta/mode_title.<mode>, for
# the refreshes after a mode change and the screens opened from this one
fzx::_mode_titles() {
  local _m _t
  declare -gA FZX_MODE_TITLES=()
  declare -F "$1::mode_titles" > /dev/null || return 0
  "$1::mode_titles"
  for _m in "${!FZX_MODE_TITLES[@]}"; do
    # no parentheses: the title goes into fzf's change-border-label(...); no >, which parts the path's screens
    _t="${FZX_MODE_TITLES[$_m]//[()<>[:cntrl:]]/}"
    FZX_MODE_TITLES[$_m]="${_t:-$_m}"
    fzx::in_session && fzx::meta_set "mode_title.$_m" "${_t:-$_m}"
  done
  return 0
}

fzx::opts_build() {
  local module="$1" label query pos
  fzx::_mode_titles "$module"
  FZX_OPTS=("${FZX_FZF_OPTS[@]}")
  FZX_HELP=()
  _FZX_BIND_SCOPE=fzx
  [[ -n "${FZX_FZF_COLORS:-}" ]] && FZX_OPTS+=("--color=$FZX_FZF_COLORS")
  # (before the module's own options: with "" they decide)
  case "${FZX_SPINNER:-}" in
    "" | fzf) ;;
    none) FZX_OPTS+=(--no-spinner) ;;
    *) FZX_OPTS+=("--spinner=$FZX_SPINNER") ;;
  esac
  if [[ "${FZX_HISTORY:-1}" == 1 ]]; then
    mkdir -p -- "$FZX_STATE_DIR/history"
    FZX_OPTS+=("--history=$FZX_STATE_DIR/history/$module")
  fi
  local prompt loading act
  fzx::prompt loaded prompt
  fzx::prompt loading loading
  # start in the loading form; load (every reload, not just the first) switches to the loaded one
  [[ -n "$loading" ]] && FZX_OPTS+=("--prompt=$loading")
  fzx::_prompt_binds "$prompt"
  fzx::cb_to _FZX_CB load
  FZX_OPTS+=(--bind "start:reload:$_FZX_CB")
  fzx::cb_to _FZX_CB source
  fzx::reload_action "$_FZX_CB" act "" bind
  fzx::bind "${FZX_KEYS[reload_hard]}" "$act" "reload: run the source again"
  fzx::bind "${FZX_KEYS[wrap]}" toggle-wrap-word "wrap the list's rows"
  # (state/preview_wrap: changed from how it starts, for the layouts, lib/layout.sh)
  local wrap=""
  # shellcheck disable=SC2016  # expanded by the bash fzf runs
  fzx::in_session && wrap='+execute-silent(f="$FZX_SESSION_DIR/state/preview_wrap"; [[ -e $f ]] && rm -f "$f" || : > "$f")'
  fzx::bind "${FZX_KEYS[preview_wrap]}" "toggle-preview-wrap$wrap" "wrap the preview"
  # print the selection and close, whatever enter does here (a default action, unless fzx runs as a picker);
  # not in the menus, whose ids mean nothing outside fzx
  [[ "$module" == menu || "$module" == actions || -z "${FZX_KEYS[print]:-}" ]] ||
    fzx::bind "${FZX_KEYS[print]}" accept "print the selection and close"
  # marking several items (--multi in the base options): a module with --no-multi gets nothing from them
  [[ -z "${FZX_KEYS[mark_down]:-}" ]] || fzx::bind "${FZX_KEYS[mark_down]}" toggle+down "mark the item and move down"
  [[ -z "${FZX_KEYS[mark_up]:-}" ]] || fzx::bind "${FZX_KEYS[mark_up]}" toggle+up "mark the item and move up"

  if fzx::in_session; then
    fzx::session_title label
    FZX_OPTS+=(
      "--listen=$FZX_SESSION_DIR/fzf.sock"
      "--border-label= $label "
    )
    fzx::cb_to _FZX_CB nav resume
    fzx::bind "${FZX_KEYS[reload_soft]}" "transform:$_FZX_CB" "restart the interface, data from cache"
    fzx::cb_to _FZX_CB nav back
    fzx::bind "${FZX_KEYS[back]}" "transform:$_FZX_CB" "back to the previous screen"
    # the menu has nowhere to go from itself
    [[ "$module" == menu || -z "${FZX_KEYS[menu]:-}" ]] ||
      fzx::bind "${FZX_KEYS[menu]}" "transform:$(fzx::cb nav menu)" "the main menu"
    # the history of screens left (fzx:history), from any screen; on a screen opened from it, the next older
    # and newer entries in its place (lib/snapshot.sh)
    [[ "$module" == fzx || -z "${FZX_KEYS[history]:-}" ]] ||
      fzx::bind "${FZX_KEYS[history]}" "transform:$(fzx::cb nav goto fzx:history)" "the history: screens left, to open again"
    if fzx::meta_get history_entry _FZX_CB 2> /dev/null && [[ -n "$_FZX_CB" ]]; then
      [[ -z "${FZX_KEYS[history_older]:-}" ]] ||
        fzx::bind "${FZX_KEYS[history_older]}" "transform:$(fzx::cb snapshot step older)" "the older history entry in place"
      [[ -z "${FZX_KEYS[history_newer]:-}" ]] ||
        fzx::bind "${FZX_KEYS[history_newer]}" "transform:$(fzx::cb snapshot step newer)" "the newer history entry in place"
    fi
    # at the root of a tree that is not kept, escape can only quit: fzf aborts without starting a callback
    # (fzx::nav escape would save the query, position and layout the owner's cleanup then removes; the exit
    # row records the abort). Child screens go back; a kept tree's root saves them for its resume.
    local _parent="" _keep=""
    if ! fzx::meta_get parent _parent && ! { fzx::meta_get keep _keep && [[ "$_keep" == 1 ]]; }; then
      fzx::bind "${FZX_KEYS[escape]}" abort "quit"
    else
      # while fzf waits for a tracked item (fzx::reload_action) it drops every key's action but a few, so a transform
      # alone would be dead until the list is read: untrack-current ends the wait
      local _esc=""
      fzx::id_nth _esc
      fzx::cb_to _FZX_CB nav escape
      fzx::bind "${FZX_KEYS[escape]}" "${_esc:+untrack-current+}transform:$_FZX_CB" "back to the previous screen; quit at the root"
    fi
    # fzf's own zoom covers --height and --popup; in a split or float fzx made, the pane is what grows
    if [[ -n "${FZX_KEYS[zoom]:-}" ]]; then
      local _zroot _zoom=""
      fzx::meta_get root _zroot || _zroot="$FZX_SESSION"
      fzx::_kv_get "$FZX_SESSIONS_DIR/$_zroot/state/placement" _zoom || _zoom=""
      # one that cannot run here falls back to inline (fzx::placement)
      fzx::require run
      [[ -n "$_zoom" ]] && ! fzx::placement_ok "$_zoom" && _zoom=""
      # shellcheck disable=SC2016  # expanded by the bash fzf runs, in the pane
      case "$_zoom" in
        split:* | float | float:*) _zoom='execute-silent(tmux resize-pane -Z -t "$TMUX_PANE")' ;;
        *) _zoom=toggle-zoom ;;
      esac
      fzx::bind "${FZX_KEYS[zoom]}" "$_zoom" "zoom to the whole window (inline: the whole terminal), and back"
    fi
    fzx::cb_to _FZX_CB nav placement next
    fzx::bind "${FZX_KEYS[popout]}" "transform:$_FZX_CB" "next placement: ${FZX_PLACEMENTS[*]}"
    [[ -n "${FZX_KEYS[popup_toggle]:-}" ]] &&
      fzx::bind "${FZX_KEYS[popup_toggle]}" "transform:$(fzx::cb nav placement popup-toggle)" "popup or the plain terminal"
    if ((${#FZX_MODES[@]} > 1)); then
      fzx::cb_to _FZX_CB mode next
      fzx::bind "${FZX_KEYS[mode_next]}" "transform:$_FZX_CB" "next mode"
      fzx::cb_to _FZX_CB mode prev
      fzx::bind "${FZX_KEYS[mode_prev]}" "transform:$_FZX_CB" "previous mode"
      # a mode row with a key jumps straight to that mode
      local _row _k _n _key _desc _flags
      while IFS=$'\t' read -r _k _n _key _desc _flags; do
        [[ -n "$_key" && "$_key" != - ]] || continue
        fzx::cb_to _FZX_CB mode "$_n"
        _FZX_BIND_SCOPE="$module" fzx::bind "$_key" "transform:$_FZX_CB" "mode: ${_desc:-$_n}"
      done < <(fzx::comp_rows mode)
    fi
    # toggles with a key flip in place; sort keys cycle (and a sort row with a key selects it)
    local _taken _i=0 _digit _shifted
    # the digits' shifted symbols (US layout): alt-! is alt-shift-1, and what terminals send for Ctrl+Shift+1
    # when set up so (Alacritty here), since fzf cannot bind ctrl-digits
    local -a _shift=("" '!' '@' '#' '$' '%' '^' '&' '*')
    fzx::_taken_keys _taken
    while IFS=$'\t' read -r _k _n _key _desc _flags; do
      _i=$((_i + 1))
      # alt-1 .. alt-8 too (alt-9 and alt-0 switch modes), unless another row or an fzx key has it: the Nth of
      # the toggles the mode on screen has, as the footer shows them (the bindings stay across modes, so the
      # callback counts); a toggle whose own key is a number keeps it
      # (and its shifted symbol, alt-! .. alt-*, the same way: alt-^ is taken by the popup toggle)
      _digit="" _shifted=""
      if [[ "${FZX_TOGGLE_DIGIT_KEYS:-1}" == 1 ]] && ((_i <= 8)); then
        _digit="alt-$_i" _shifted="alt-${_shift[_i]}"
        [[ "$_taken" == *" $_digit "* ]] && _digit=""
        [[ "$_taken" == *" $_shifted "* ]] && _shifted=""
      fi
      [[ -n "$_key" && "$_key" != - ]] &&
        _FZX_BIND_SCOPE="$module" fzx::bind "$_key" "transform:$(fzx::cb toggle "$_n")" "toggle: ${_desc:-$_n}"
      [[ -n "$_digit" ]] &&
        _FZX_BIND_SCOPE="$module" fzx::bind "$_digit" "transform:$(fzx::cb toggle "+$_i")" "toggle $_i of the footer's"
      [[ -n "$_shifted" ]] &&
        _FZX_BIND_SCOPE="$module" fzx::bind "$_shifted" "transform:$(fzx::cb toggle "+$_i")" "toggle $_i of the footer's"
    done < <(fzx::comp_rows toggle)
    if (($(fzx::comp_rows sort | wc -l) > 1)); then
      fzx::cb_to _FZX_CB sort next
      fzx::bind "${FZX_KEYS[sort_next]}" "transform:$_FZX_CB" "next sort order"
      fzx::cb_to _FZX_CB sort prev
      fzx::bind "${FZX_KEYS[sort_prev]}" "transform:$_FZX_CB" "previous sort order"
      while IFS=$'\t' read -r _k _n _key _desc _flags; do
        [[ -n "$_key" && "$_key" != - ]] || continue
        fzx::cb_to _FZX_CB sort "$_n"
        _FZX_BIND_SCOPE="$module" fzx::bind "$_key" "transform:$_FZX_CB" "sort: ${_desc:-$_n}"
      done < <(fzx::comp_rows sort)
    fi
    # a click on a column of the header row sorts by it, where the module has sorts to pick from
    if (($(fzx::comp_rows sort | wc -l) > 1)); then
      fzx::cb_to _FZX_CB sort click
      FZX_OPTS+=(--bind "click-header:transform:$_FZX_CB")
    fi
    # a click on the component line's modes, toggles, sort or scope
    [[ "${FZX_HEADER_POSITION:-footer}" == header ]] || FZX_OPTS+=(--bind "click-footer:transform:$(fzx::cb click)")
    # the search scope: which columns the query matches
    if fzx::comp_has scope && [[ -n "${FZX_KEYS[scope]:-}" ]]; then
      fzx::cb_to _FZX_CB scope next
      fzx::bind "${FZX_KEYS[scope]}" "transform:$_FZX_CB" "next search scope: the columns the query matches"
      while IFS=$'\t' read -r _k _n _key _desc _flags; do
        [[ -n "$_key" && "$_key" != - ]] || continue
        fzx::cb_to _FZX_CB scope "$_n"
        _FZX_BIND_SCOPE="$module" fzx::bind "$_key" "transform:$_FZX_CB" "scope: ${_desc:-$_n}"
      done < <(fzx::comp_rows scope)
    fi
    # restore what the previous interface of this session saved before become()
    # result-final: once the list is complete (load is the prompt's); then it unbinds itself
    fzx::state_get pos pos && [[ "$pos" =~ ^[0-9]+$ ]] && ((pos > 1)) &&
      FZX_OPTS+=(--bind "result-final:pos($pos)+unbind(result-final)")
  else
    fzx::title_paint label "$module${FZX_MODE:+:${FZX_MODE_TITLES[$FZX_MODE]:-$FZX_MODE}}"
    FZX_OPTS+=("--border-label= $label ")
  fi

  # the sort keys are always the sort's: with nothing to switch to they do nothing, rather than reach fzf's
  # own binding for the key (ctrl-/ and ctrl-_ wrap the list)
  if ! fzx::in_session || (($(fzx::comp_rows sort | wc -l) < 2)); then
    fzx::bind "${FZX_KEYS[sort_next]}" ignore "next sort order (none here)"
    fzx::bind "${FZX_KEYS[sort_prev]}" ignore "previous sort order (none here)"
  fi

  # the module's opts hook may set these for its action bindings (lib/actions.sh)
  # shellcheck disable=SC2034
  FZX_ACTION_ARGS='{+s1}'
  # shellcheck disable=SC2034
  declare -gA FZX_ACTION_ARGS_FOR=()
  # what a confirm names instead of the action's arguments (lib/actions.sh)
  # shellcheck disable=SC2034
  FZX_CONFIRM_ITEMS=""
  # shellcheck disable=SC2034
  declare -gA FZX_CONFIRM_ITEMS_FOR=()
  # what a copy names instead of its arguments (lib/actions.sh)
  # shellcheck disable=SC2034
  declare -gA FZX_NOTE_ITEMS_FOR=()
  local own_enter=0
  # shellcheck disable=SC2034  # a module's opts hook sets it; read by fzx::output_binds
  FZX_OUTPUT_ENTER_ASKS=0
  if declare -F "$module::opts" > /dev/null; then
    _FZX_BIND_SCOPE="$module"
    "$module::opts" || return 1
    _FZX_BIND_SCOPE=fzx
    # columns split on blanks (no --delimiter): a field's own blanks are padding
    if [[ "$FZX_ACTION_ARGS" == '{+s1}' && " ${FZX_OPTS[*]} " != *" --delimiter"* ]]; then
      FZX_ACTION_ARGS='{+1}'
      [[ -n "${FZX_ACTION_ARGS_FOR[copy]:-}" ]] || FZX_ACTION_ARGS_FOR['copy']='{+1}'
    fi
    fzx::require actions
    fzx::_module_bound "$module" enter && own_enter=1
  fi
  # what was typed, saved before become(): after the module's own starting query (fzf takes the last), also when it
  # was cleared
  if fzx::in_session && fzx::state_get query query && [[ -n "$query" || " ${FZX_OPTS[*]} " == *" --query="* ]]; then
    FZX_OPTS+=("--query=$query")
  fi
  # a view with a header row (lib/header.sh) shows the source's first line as fzf's header, unless the
  # module always has one
  local header_own=0
  if [[ " ${FZX_OPTS[*]} " == *" --header-lines="* ]]; then
    header_own=1
  elif [[ "${FZX_SORT_HEADER:-0}" == 1 ]]; then
    FZX_OPTS+=(--header-lines=1)
  fi
  fzx::in_session && fzx::meta_set header_own "$header_own"
  # what keeps the cursor on its item across reloads (fzx::reload_action)
  local id_nth=""
  fzx::id_nth id_nth
  [[ -n "$id_nth" && " ${FZX_OPTS[*]} " != *" --id-nth="* ]] && FZX_OPTS+=("--id-nth=$id_nth")
  # FZX_READ0=1 (a module's opts hook may set it): items end with NUL and may span lines; the callbacks
  # count them by NUL (meta/read0)
  [[ "${FZX_READ0:-0}" == 1 ]] && FZX_OPTS+=(--read0 --highlight-line)
  fzx::in_session && fzx::meta_set read0 "${FZX_READ0:-0}"
  # piped lines (lib/stdin.sh): fzf shows them as they came, over the module's own fields
  if fzx::in_session; then
    fzx::require stdin
    fzx::stdin_on && fzx::stdin_opts
  fi
  fzx::_freeze_opts
  # the search scope, over the module's own --nth (fields as they are after the split above)
  if fzx::in_session && [[ -n "${FZX_SCOPE:-}" ]]; then
    local scope_nth
    fzx::comp_scope_nth "$FZX_SCOPE" scope_nth
    FZX_OPTS+=("--nth=$scope_nth")
  fi
  fzx::_preview2_opts
  fzx::require actions
  fzx::actions_bind "$module"
  # the menus have no actions, but the yank keys still report in the footer rather than reach fzfrc's, which
  # copy hidden fields and report by notify-send
  if fzx::in_session; then
    local _copy_args='{+s1}'
    [[ -n "${FZX_ACTION_ARGS_FOR[copy]:-}" ]] && _copy_args="${FZX_ACTION_ARGS_FOR[copy]}"
    fzx::comp_field action copy key _ ||
      fzx::bind ctrl-y "transform($(fzx::cb notify copy "$_copy_args"))" "copy the selection"
    fzx::comp_field action copy-line key _ ||
      fzx::bind alt-y "transform($(fzx::cb notify copy-line '{+}'))" "copy the whole lines"
  fi
  # --to / --loop: enter sends the selection (lib/output.sh)
  fzx::require output
  fzx::output_binds "$module" "$own_enter"
  fzx::_component_place
  # debug view in the preview; standalone has no session, so only the variables
  # (pressed again, the regular preview: lib/callback.sh's debug-key)
  if fzx::in_session; then
    fzx::cb_to _FZX_CB debug-key
    fzx::bind "${FZX_KEYS[debug]}" "transform:$_FZX_CB" "debug: session state, FZF_* and FZX_* variables (again: off)"
  else
    fzx::bind "${FZX_KEYS[debug]}" "transform:[[ \$FZF_ACTION == clear-screen ]] && echo 'refresh-preview+put()' || echo \"show-preview+clear-screen+preview:env | grep -E '^(FZX|FZF)_' | sort\"" "debug: FZX_* and FZF_* variables (again: off)"
  fi
  local hk help_keys=()
  fzx::split_keys "${FZX_KEYS[help]}" help_keys
  for hk in "${help_keys[@]}"; do [[ -n "$hk" ]] && FZX_HELP+=("fzx"$'\t'"$hk"$'\t'"this help"); done
  fzx::_help_bind "$module"
  fzx::_layout_binds
  fzx::_trace_binds
  # the history entry's copy, put before the keys that leave the screen, once all are bound (lib/snapshot.sh)
  fzx::require snapshot
  fzx::snap_binds "$module"
  fzx::snap_restore_bind
}

# fzx::history_prefix <var>: on a screen opened from a history entry, its place ("3/15 ", dim) to start the
# header with; else nothing
fzx::history_prefix() {
  local _hp=""
  printf -v "$1" '%s' ""
  fzx::in_session && fzx::meta_get history_pos _hp 2> /dev/null && [[ -n "$_hp" ]] || return 0
  printf -v "$1" '\e[%sm%s\e[0m ' "${FZX_COLORS[history_pos]:-2;37}" "$_hp"
}

# put the component line in the footer, or in the header above the module's own header (which is kept
# in meta/header for the in-place refreshes); a history entry's place starts the header
fzx::_component_place() {
  local line i h="" pre
  fzx::component_line line
  fzx::history_prefix pre
  if [[ "${FZX_HEADER_POSITION:-footer}" == header ]]; then
    for ((i = ${#FZX_OPTS[@]} - 1; i >= 0; i--)); do
      if [[ "${FZX_OPTS[i]}" == --header=* ]]; then
        h="${FZX_OPTS[i]#--header=}"
        unset 'FZX_OPTS[i]'
        FZX_OPTS=("${FZX_OPTS[@]}")
        break
      fi
    done
    fzx::in_session && fzx::meta_set header "$h"
    [[ -n "$pre$line$h" ]] && FZX_OPTS+=("--header=$pre$line${line:+${h:+$'\n'}}$h")
  else
    [[ -n "$line" ]] && FZX_OPTS+=("--footer=$line")
    if [[ -n "$pre" ]]; then
      for ((i = ${#FZX_OPTS[@]} - 1; i >= 0; i--)); do
        [[ "${FZX_OPTS[i]}" == --header=* ]] && { h="${FZX_OPTS[i]#--header=}"; unset 'FZX_OPTS[i]'; break; }
      done
      FZX_OPTS=("${FZX_OPTS[@]}" "--header=$pre$h")
    fi
  fi
}

# print FZX_OPTS as a readable, copy-pastable fzf command; a flag and its separate value share a line
fzx::opts_print() {
  local i opt sep
  printf 'fzf'
  for ((i = 0; i < ${#FZX_OPTS[@]}; i++)); do
    opt="${FZX_OPTS[i]}"
    sep=' \\\n  '
    ((i > 0)) && [[ "${FZX_OPTS[i - 1]}" == --* && "${FZX_OPTS[i - 1]}" != *=* && "$opt" != -* ]] && sep=' '
    if [[ "$opt" =~ ^[A-Za-z0-9_./=:,%+-]+$ ]]; then
      printf '%b%s' "$sep" "$opt"
    else
      printf '%b%s' "$sep" "${opt@Q}"
    fi
  done
  printf ' \\\n  < /dev/null\n'
}
