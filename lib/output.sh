#!/usr/bin/env bash
# output: where the selection goes besides fzf's accept (docs/design.md, "Output: --to and --loop").
#   --to TARGET   enter sends the selection into a tmux pane (FZX_OUTPUT_PANE, a pane id resolved once at
#                 launch, so the pane is found again wherever it moves) as a bracketed paste; --submit
#                 (FZX_OUTPUT_SUBMIT=1) presses Enter after it
#   --loop        the list stays open (FZX_LOOP=1): enter sends the selection to the pane, or to fzx's
#                 output, then clears the selection and reloads; ctrl-] sends and closes
# Both make fzx a picker (FZX_PRINT=1). What goes out is what fzf's accept would print (--accept-nth), or
# what a default action flagged print prints (history's and snippets' insert), or what the action the
# module's opts hook names in FZX_OUTPUT_ACTION prints (tasks' command line for a pane). The text ends with
# a newline unless the opts hook sets FZX_OUTPUT_NEWLINE=0 (a command line; kept in meta/output_newline for
# the screen's callbacks) or --submit.

# fzx::output_resolve <target> <placement> <var>: the pane id (%N) TARGET names: left, right, up or down,
# the neighbour of the pane fzx starts in ($TMUX_PANE); anything else a tmux target (%N, SESSION:W.P,
# {last}). Inline (an empty placement) that pane itself is refused: the text would land in fzf.
fzx::output_resolve() {
  local _t="$1" _place="$2" _id=""
  if [[ -z "${TMUX:-}" ]]; then
    printf 'fzx: --to needs tmux\n' >&2
    return 2
  fi
  case "$_t" in
    left | right | up | down)
      if [[ -z "${TMUX_PANE:-}" ]]; then
        printf 'fzx: --to %s: TMUX_PANE is not set\n' "$_t" >&2
        return 2
      fi
      _id="$(fzx::_output_neighbour "$_t")"
      [[ -n "$_id" ]] || { printf 'fzx: --to %s: no pane %s of %s\n' "$_t" "$_t" "$TMUX_PANE" >&2 && return 2; }
      ;;
    *) _id="$(tmux display-message -p -t "$_t" '#{pane_id}' 2> /dev/null)" ;;
  esac
  if [[ ! "$_id" =~ ^%[0-9]+$ ]]; then
    printf 'fzx: --to %s: no such pane\n' "$_t" >&2
    return 2
  fi
  if [[ -z "$_place" && "$_id" == "${TMUX_PANE:-}" ]]; then
    printf 'fzx: --to %s: that is the pane fzf runs in\n' "$_t" >&2
    return 2
  fi
  printf -v "$3" '%s' "$_id"
}

# fzx::output_auto: a module whose config sets FZX_OUTPUT_CLAUDE=1 (todos), launched in tmux with no target,
# sends to the window's Claude Code pane: as --to PANE --loop, or --to PANE alone in a popup (fzx's popup or
# float, or a tmux display-popup: the list closes after a send). FZX_OUTPUT_LOOP=1 (todos) makes --loop the
# default, in a popup too and with no Claude pane found (enter then prints and the list stays). --loop given
# still gets the Claude pane; --print alone (a one-shot pick, e.g. a shell widget's) is left as it is.
# Decided on the tree's first launch only (state/output_auto), so the target and loop keys stay the user's
# after it; the choice is kept in the root's state/output_pane and output_loop as those keys keep theirs. The
# module's opts hook ran first: a target it set (todos --paste) wins. FZX_OUTPUT_CLAUDE_DIR (the opts hook's;
# default: here) is the directory whose git project picks among several Claude panes.
fzx::output_auto() {
  local _d _pane="" _place="" _popup=0 _loop="${FZX_OUTPUT_LOOP:-0}"
  [[ "${FZX_OUTPUT_CLAUDE:-0}" == 1 || "$_loop" == 1 ]] || return 0
  [[ "${FZX_PRINT:-0}" == 1 && "${FZX_LOOP:-0}" != 1 ]] && return 0
  [[ -z "${_FZX_ROOT_SESSION:-}" || "${_FZX_ROOT_SESSION}" == "${FZX_SESSION:-}" ]] || return 0
  fzx::_output_root_dir _d
  [[ -d "$_d/state" && ! -e "$_d/state/output_auto" ]] || return 0
  fzx::_kv_set "$_d/state/output_auto" 1
  if [[ "${FZX_OUTPUT_CLAUDE:-0}" == 1 && -n "${TMUX:-}" && -z "${FZX_OUTPUT_PANE:-}" ]]; then
    fzx::_kv_get "$_d/state/placement" _place || _place=""
    fzx::output_in_popup "$_place" && _popup=1
    if fzx::output_claude_pane "$_popup" "${FZX_OUTPUT_CLAUDE_DIR:-$PWD}" _pane; then
      export FZX_OUTPUT_PANE="$_pane" FZX_PRINT=1
      fzx::_kv_set "$_d/state/output_pane" "$_pane"
      ((_popup)) || _loop=1
      fzx::log info "output: the Claude Code pane $_pane in this window is the target"
    fi
  fi
  if [[ "$_loop" == 1 && "${FZX_LOOP:-0}" != 1 ]]; then
    export FZX_LOOP=1 FZX_PRINT=1
    fzx::_kv_set "$_d/state/output_loop" 1
    fzx::log info "output: --loop by default"
  fi
}

# fzx::output_in_popup <placement>: fzf is not drawn in a pane of the layout: fzx's own popup or float; a tmux
# display-popup, which tmux 3.9 makes a floating pane of its own (TMUX_PANE is it); an older tmux's popup, which
# has no TMUX_PANE, or the terminal of another pane than fzx's
fzx::output_in_popup() {
  local _tty _ptty _fl
  [[ "$1" == popup* || "$1" == float* ]] && return 0
  [[ -n "${TMUX_PANE:-}" ]] || return 0
  IFS=' ' read -r _ptty _fl < <(tmux display-message -p -t "$TMUX_PANE" '#{pane_tty} #{pane_floating_flag}' 2> /dev/null)
  [[ "${_fl:-0}" == 1 ]] && return 0
  _tty="$(ps -o tty= -p "$$" 2> /dev/null)" _tty="${_tty// /}"
  [[ -n "$_tty" && "$_tty" != "?" && -n "$_ptty" && "/dev/$_tty" != "$_ptty" ]]
}

# fzx::output_claude_pane <popup 0|1> <dir> <var>: the pane running Claude Code (pane_current_command claude, or X.Y.Z)
# in the window of $TMUX_PANE (else the client's): the only one, else the one whose directory is in dir's git
# project; none when that leaves none or several. Outside a popup fzx's own pane is no candidate.
fzx::output_claude_pane() {
  local _popup="$1" _dir="$2" _id _cmd _path _ids=() _paths=() _top _t _hit="" _n=0 _i
  while IFS=$'\t' read -r _id _cmd _path; do
    # claude, or a native install's binary, named by its version
    [[ "$_cmd" == claude || "$_cmd" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || continue
    ((_popup)) || [[ "$_id" != "${TMUX_PANE:-}" ]] || continue
    _ids+=("$_id") _paths+=("$_path")
  done < <(tmux list-panes ${TMUX_PANE:+-t "$TMUX_PANE"} -F $'#{pane_id}\t#{pane_current_command}\t#{pane_current_path}' 2> /dev/null)
  ((${#_ids[@]})) || return 1
  if ((${#_ids[@]} == 1)); then
    printf -v "$3" '%s' "${_ids[0]}"
    return 0
  fi
  _top="$(git -C "$_dir" rev-parse --show-toplevel 2> /dev/null)" || return 1
  for ((_i = 0; _i < ${#_ids[@]}; _i++)); do
    _t="$(git -C "${_paths[_i]}" rev-parse --show-toplevel 2> /dev/null)" || continue
    [[ "$_t" == "$_top" ]] && _hit="${_ids[_i]}" && _n=$((_n + 1))
  done
  ((_n == 1)) || return 1
  printf -v "$3" '%s' "$_hit"
}

# fzx::_output_neighbour <left|right|up|down>: the pane next to $TMUX_PANE that way: the nearest one that
# shares rows (left, right) or columns (up, down) with it, the one sharing the most when several are as
# near; floating panes are not in the layout and are left out, and so are panes that carry one of the
# FZX_OUTPUT_SKIP_MARKS pane options (space-separated; default @test_progress: test-progress's pane, split
# off Claude's, sits between it and the todos picker), so the pane beyond is found
fzx::_output_neighbour() {
  local fmt='#{pane_id} #{pane_left} #{pane_top} #{pane_right} #{pane_bottom} #{pane_floating_flag}' mark n=0
  for mark in ${FZX_OUTPUT_SKIP_MARKS-@test_progress}; do
    [[ "$mark" =~ ^@[A-Za-z0-9_-]+$ ]] && fmt+=" #{?#{$mark},1,0}" && n=$((n + 1))
  done
  tmux list-panes -t "$TMUX_PANE" -F "$fmt" 2> /dev/null |
    awk -v me="$TMUX_PANE" -v dir="$1" -v marks="$n" '
      {
        id[NR] = $1; l[NR] = $2; t[NR] = $3; r[NR] = $4; b[NR] = $5; fl[NR] = $6; if ($1 == me) m = NR
        for (k = 7; k < 7 + marks; k++) if ($k == 1) fl[NR] = 1
      }
      END {
        if (!m) exit 1
        best = 0
        for (i = 1; i <= NR; i++) {
          if (i == m || fl[i] == 1) continue
          if (dir == "left" || dir == "right") { lo = t[i] > t[m] ? t[i] : t[m]; hi = b[i] < b[m] ? b[i] : b[m] }
          else { lo = l[i] > l[m] ? l[i] : l[m]; hi = r[i] < r[m] ? r[i] : r[m] }
          ov = hi - lo + 1
          if (ov <= 0) continue
          if (dir == "left") { if (r[i] >= l[m]) continue; gap = l[m] - r[i] }
          else if (dir == "right") { if (l[i] <= r[m]) continue; gap = l[i] - r[m] }
          else if (dir == "up") { if (b[i] >= t[m]) continue; gap = t[m] - b[i] }
          else { if (t[i] <= b[m]) continue; gap = t[i] - b[m] }
          if (!best || gap < bgap || (gap == bgap && ov > bov)) { best = i; bgap = gap; bov = ov }
        }
        if (best) print id[best]
      }'
}

# fzx::output_send_pane <pane> <delay> <line...>: the lines into the pane as a bracketed paste, so nothing
# runs; with FZX_OUTPUT_SUBMIT=1 Enter follows. The text has no newline at its end then, nor with
# FZX_OUTPUT_NEWLINE=0. A delay (seconds,
# 0: none) hands the paste to the tmux server for later: when fzf closes with it (a popup, a pane of its
# own in tmux 3.9), the target may still be running the command that opened it. Every send has a buffer
# of its own, so sends close together cannot overwrite one another before tmux pastes them.
fzx::output_send_pane() {
  local pane="$1" delay="$2" buf text cmd
  shift 2
  if [[ ! "$pane" =~ ^%[0-9]+$ ]]; then
    printf 'not a tmux pane id (%%N): %s\n' "$pane" >&2
    return 2
  fi
  (($#)) || return 0
  # display-message succeeds for a pane that is gone (empty output), so its answer is compared
  if [[ "$(tmux display-message -p -t "$pane" '#{pane_id}' 2> /dev/null)" != "$pane" ]]; then
    printf 'pane %s is gone\n' "$pane" >&2
    return 1
  fi
  buf="fzx-out-$BASHPID-$RANDOM"
  printf -v text '%s\n' "$@"
  [[ "${FZX_OUTPUT_SUBMIT:-0}" == 1 || "${FZX_OUTPUT_NEWLINE:-1}" == 0 ]] && text="${text%$'\n'}"
  printf '%s' "$text" | tmux load-buffer -b "$buf" - || return
  cmd="tmux paste-buffer -p -d -b $buf -t $pane"
  [[ "${FZX_OUTPUT_SUBMIT:-0}" == 1 ]] && cmd+=" && tmux send-keys -t $pane Enter"
  if [[ "$delay" == 0 ]]; then
    bash -c "$cmd"
  else
    tmux run-shell -b -d "$delay" "$cmd"
  fi
}

# fzx::_output_root_dir <var>: the root session's directory, where the tree's runtime --to and --loop live
fzx::_output_root_dir() {
  local _r="${_FZX_ROOT_SESSION:-}"
  [[ -n "$_r" ]] || fzx::meta_get root _r 2> /dev/null || _r="${FZX_SESSION:-}"
  printf -v "$1" '%s/%s' "$FZX_SESSIONS_DIR" "$_r"
}

# fzx::output_state: --to and --loop as the tree has them now, over the launch's environment: the root's
# state/output_pane (FZX_KEYS[output_target] set it, or it was found gone: empty) and state/output_loop
# (FZX_KEYS[output_loop]: 0 or 1), exported so a screen launched from here starts with them
fzx::output_state() {
  local _d _v
  fzx::in_session && [[ -n "${FZX_SESSIONS_DIR:-}" ]] || return 0
  fzx::_output_root_dir _d
  fzx::_kv_get "$_d/state/output_pane" _v && export FZX_OUTPUT_PANE="$_v"
  fzx::_kv_get "$_d/state/output_loop" _v && export FZX_LOOP="$_v"
  return 0
}

# fzx::output_pane_gone <pane>: tmux says it has no such pane. Only that answer: a call that fails otherwise
# (a busy server, a lost connection) is no reason to drop the target. display-message prints nothing and
# succeeds for a pane that is gone, so has-session asks, and its error names what it cannot find.
fzx::output_pane_gone() {
  local _err
  _err="$(tmux has-session -t "$1" 2>&1 > /dev/null)" && return 1
  [[ "$_err" == *"can't find "* ]]
}

# fzx::_output_focus_traced: FZX_TRACE logs the focus event, whose binding unbind(focus) would take too
fzx::_output_focus_traced() {
  [[ -n "${FZX_TRACE:-}" ]] && [[ "$FZX_TRACE" == all || ",${FZX_TRACE// /,}," == *,focus,* ]]
}

# fzx::_output_pane_set <pane|""> <message> <color> <var>: the tree's target is PANE now (empty: none): kept
# on the root; the actions that say so (a footer note) and put the info line's mark in (change-info-command)
# into VAR. The focus check is bound while there is a pane to check, and unbound without one (unless
# FZX_TRACE logs focus).
fzx::_output_pane_set() {
  local _d __ops_act __ops_info
  fzx::_output_root_dir _d
  fzx::_kv_set "$_d/state/output_pane" "$1"
  export FZX_OUTPUT_PANE="$1"
  fzx::log info "output: target ${1:-none}"
  fzx::require callback
  fzx::footer_note "$2" "$3" __ops_act
  if [[ -n "$1" ]]; then
    __ops_act+="+rebind(focus)"
  elif ! fzx::_output_focus_traced; then
    __ops_act+="+unbind(focus)"
  fi
  fzx::_output_info_action __ops_info
  printf -v "$4" '%s+%s' "$__ops_act" "$__ops_info"
}

# fzx::_output_info_cmd <var>: the info command that puts the target's mark (fzx::output_target) after fzf's
# info, the mark written in, single-quoted; empty without a target. fzf runs it on every info update, and it
# starts nothing but the shell.
fzx::_output_info_cmd() {
  local _m _q="'\\''"
  fzx::output_target _m
  [[ -n "$_m" ]] || { printf -v "$1" '%s' "" && return 0; }
  # shellcheck disable=SC2016  # $FZF_INFO is the info command's, expanded when fzf runs it
  printf -v "$1" 'printf %%s "$FZF_INFO"'"'  %s'" "${_m//\'/$_q}"
}

# fzx::_output_info_action <var>: change-info-command with the target's info command; without a target
# change-info-command(), which gives fzf's own info line back
fzx::_output_info_action() {
  local _c
  fzx::_output_info_cmd _c
  fzx::action_arg change-info-command "$_c" "$1" || printf -v "$1" '%s' "change-info-command()"
}

# fzx::output_check: on focus (a bg-transform, bound only while there is a target), the target pane still
# there; when tmux has no such pane any more the target is dropped (enter prints from then on) and the footer
# says so
fzx::output_check() {
  local pane act
  fzx::output_state
  pane="${FZX_OUTPUT_PANE:-}"
  [[ -n "$pane" ]] || return 0
  fzx::output_pane_gone "$pane" || return 0
  fzx::require config
  [[ -n "${_FZX_CB_CONFIG:-}" ]] || fzx::config_load "$FZX_MODULE_DIR" "$FZX_MODULE"
  fzx::_output_pane_set "" "✗ pane $pane is gone: enter prints now (${FZX_KEYS[output_target]:-the target key} picks another)" \
    "${FZX_COLORS[notify_fail]:-}" act
  printf '%s' "$act"
}

# fzx::output_pick: FZX_KEYS[output_target]: tmux's pane numbers over fzx's own pane (display-panes, a pane
# mode in tmux 3.9: -P prints the pane picked, nothing on escape); the pane picked is the target from then
# on. fzx's own pane is refused inline, where the text would land in fzf.
fzx::output_pick() {
  local pane act me="${TMUX_PANE:-}" place="" d
  fzx::require config
  [[ -n "${_FZX_CB_CONFIG:-}" ]] || fzx::config_load "$FZX_MODULE_DIR" "$FZX_MODULE"
  if [[ -z "${TMUX:-}" || -z "$me" ]]; then
    fzx::require callback
    fzx::footer_note "✗ a target pane needs tmux" "${FZX_COLORS[notify_fail]:-}" act
    printf '%s' "$act"
    return 0
  fi
  # display-panes -P (a pane mode that prints the pane picked) is tmux 3.9's; an older one would fail as
  # escape does, and the key would seem to do nothing
  if ! fzx::_output_pick_supported; then
    fzx::require callback
    fzx::footer_note "✗ picking a pane needs tmux 3.9 (display-panes -P)" "${FZX_COLORS[notify_fail]:-}" act
    printf '%s' "$act"
    return 0
  fi
  pane="$(tmux display-panes -P -d 0 -t "$me" 2> /dev/null)" || pane=""
  [[ -n "$pane" ]] || return 0
  # inline (no placement on the root) the text would land in fzf
  fzx::_output_root_dir d
  fzx::_kv_get "$d/state/placement" place || place=""
  if [[ ! "$pane" =~ ^%[0-9]+$ ]] || [[ "$pane" == "$me" && -z "$place" ]]; then
    fzx::require callback
    fzx::footer_note "✗ $pane is the pane fzf runs in" "${FZX_COLORS[notify_fail]:-}" act
    printf '%s' "$act"
    return 0
  fi
  fzx::_output_pane_set "$pane" "→ enter sends to $pane" "${FZX_COLORS[notify_ok]:-}" act
  printf '%s' "$act"
}

# fzx::_output_pick_supported: this tmux's display-panes takes -P (its usage line lists the flag)
fzx::_output_pick_supported() {
  [[ "$(tmux list-commands display-panes 2> /dev/null)" =~ \[-[A-Za-z]*P[A-Za-z]*\] ]]
}

# fzx::output_loop_toggle: FZX_KEYS[output_loop]: the list stays open after enter, or closes with it; the
# border title's mark follows
fzx::output_loop_toggle() {
  local d loop=0 label act msg
  fzx::output_state
  [[ "${FZX_LOOP:-0}" == 1 ]] || loop=1
  fzx::_output_root_dir d
  fzx::_kv_set "$d/state/output_loop" "$loop"
  export FZX_LOOP="$loop"
  fzx::log info "output: loop $loop"
  local marks
  fzx::output_title marks
  fzx::meta_set title_marks "$marks"
  fzx::require opts
  fzx::session_title label
  fzx::require config callback
  [[ -n "${_FZX_CB_CONFIG:-}" ]] || fzx::config_load "$FZX_MODULE_DIR" "$FZX_MODULE"
  if ((loop)); then msg="loop on: enter sends and stays open"; else msg="loop off: enter sends and closes"; fi
  fzx::footer_note "$msg" "${FZX_COLORS[notify_ok]:-}" act
  fzx::action_arg change-border-label " $label " label || label="change-border-label( ${label//[()]/} )"
  printf '%s+%s' "$label" "$act"
}

# fzx::output_file <var>: the root session's out file, where --loop without --to collects the output
fzx::output_file() {
  local _root=""
  fzx::meta_get root _root || _root="$FZX_SESSION"
  printf -v "$1" '%s/%s/out' "$FZX_SESSIONS_DIR" "$_root"
}

# fzx::_output_template <var>: what fzf's accept prints of a row, as an --accept-nth template: the module's
# own template ({1}:{2}), an index expression made one ({3}), or the whole row ({})
fzx::_output_template() {
  local _i _a=""
  for ((_i = 0; _i < ${#FZX_OPTS[@]}; _i++)); do
    case "${FZX_OPTS[_i]}" in
      --accept-nth) _a="${FZX_OPTS[_i + 1]:-}" ;;
      --accept-nth=*) _a="${FZX_OPTS[_i]#--accept-nth=}" ;;
    esac
  done
  if [[ -z "$_a" ]]; then
    _a='{}'
  elif [[ "$_a" != *'{'* ]]; then
    _a="{$_a}"
  fi
  printf -v "$1" '%s' "$_a"
}

# fzx::_output_exprs <template> <array var>: the template's field expressions in order ({n} left out: the
# rows' indexes come with every call)
fzx::_output_exprs() {
  local _rest="$1" _e
  local -n __oe="$2"
  __oe=()
  while [[ "$_rest" =~ \{([^{}]*)\} ]]; do
    _e="${BASH_REMATCH[1]}"
    _rest="${_rest#*"${BASH_REMATCH[0]}"}"
    [[ "$_e" == n ]] || __oe+=("$_e")
  done
}

# fzx::_output_placeholders <template> <var>: the callback's arguments for it: the selected rows' indexes,
# "--", then each expression's values for every row ({+n} -- {+3} or {+1} {+2})
fzx::_output_placeholders() {
  local _exprs=() _e _p='{+n} --'
  fzx::_output_exprs "$1" _exprs
  for _e in "${_exprs[@]}"; do _p+=" {+${_e:+s}$_e}"; done
  printf -v "$2" '%s' "$_p"
}

# fzx::_output_items <array var> <template> <indexes...> -- <values...>: the rows as accept prints them,
# the template filled in for each (values come expression by expression, one per row)
fzx::_output_items() {
  local -n __oi="$1"
  local _tpl="$2" _idx=() _n _k _j _rest _out _e _v
  shift 2
  while (($#)) && [[ "$1" != -- ]]; do _idx+=("$1") && shift; done
  (($#)) && shift
  __oi=()
  _n="${#_idx[@]}"
  for ((_j = 0; _j < _n; _j++)); do
    _rest="$_tpl" _out="" _k=0
    while [[ "$_rest" =~ \{([^{}]*)\} ]]; do
      _e="${BASH_REMATCH[1]}"
      _out+="${_rest%%"${BASH_REMATCH[0]}"*}"
      _rest="${_rest#*"${BASH_REMATCH[0]}"}"
      if [[ "$_e" == n ]]; then
        _v="${_idx[_j]}"
      else
        _v="${*:$((_k * _n + _j + 1)):1}"
        _k=$((_k + 1))
      fi
      _out+="$_v"
    done
    __oi+=("$_out$_rest")
  done
}

# fzx::output_binds <module> <own enter>: with --to or --loop, enter (and FZX_KEYS[print]) send the selection
# through `fzx _cb output`. Not in the menus, whose ids mean nothing outside fzx, nor where the module's opts
# hook bound enter itself, unless it set FZX_OUTPUT_ENTER_ASKS=1: then enter stays the module's, and the action
# that sends is kept in the screen's meta output_enter for its enter callback to answer with (glyphs: on a
# glyph; in blocks enter opens the block). Standalone there is no callback.
fzx::output_binds() {
  local module="$1" own_enter="$2" pane="${FZX_OUTPUT_PANE:-}" loop=0 args="" tpl ph desc enter_act close_act
  local _k _n _key _desc _flags __ob_a
  fzx::in_session || return 0
  fzx::meta_set output_enter ""
  # the tree's target and loop as they are now (changed by the keys below, or a target found gone)
  fzx::output_state
  fzx::output_auto
  pane="${FZX_OUTPUT_PANE:-}"
  [[ "${FZX_LOOP:-0}" == 1 ]] && loop=1
  # a launch of this session before may have left marks; a screen that sends nothing shows none
  fzx::meta_set title_marks ""
  # a screen of a tree launched with --to or --loop keeps its keys when both were turned off since: only
  # those keys (and a target found gone) leave state/output_* on the root
  local _rd
  fzx::_output_root_dir _rd
  ((loop)) || [[ -n "$pane" || -f "$_rd/state/output_pane" || -f "$_rd/state/output_loop" ]] || return 0
  [[ "$module" == menu || "$module" == actions ]] && return 0
  if ((own_enter)) && [[ "${FZX_OUTPUT_ENTER_ASKS:-0}" != 1 ]]; then
    # say so on the screen, not only in the log: the flags were asked for and do nothing here
    local flags note
    flags="${pane:+--to}" && ((loop)) && flags+="${flags:+/}--loop"
    fzx::log info "output: $module binds enter itself; $flags leave it"
    fzx::require callback
    fzx::footer_note "$flags: $module binds enter itself" "${FZX_COLORS[notify_fail]:-}" note
    FZX_OPTS+=(--bind "start:+$note")
    return 0
  fi
  # the action the opts hook names, else a default action that prints a value: its output is what goes out
  if [[ -n "${FZX_OUTPUT_ACTION:-}" ]]; then
    fzx::action_args "$FZX_OUTPUT_ACTION" "" __ob_a
    args="action $FZX_OUTPUT_ACTION $__ob_a"
  fi
  [[ -n "$args" ]] || while IFS=$'\t' read -r _k _n _key _desc _flags; do
    if [[ ",$_flags," == *,default,* && ",$_flags," == *,print,* ]]; then
      fzx::action_args "$_n" "$_flags" __ob_a
      args="action $_n $__ob_a"
      break
    fi
  done < <(fzx::comp_rows action)
  if [[ -z "$args" ]]; then
    fzx::_output_template tpl
    fzx::meta_set accept "$tpl"
    fzx::_output_placeholders "$tpl" ph
    args="items $ph"
  fi
  if [[ -n "$pane" ]]; then
    desc="paste the selection into $pane"
    [[ "${FZX_OUTPUT_SUBMIT:-0}" == 1 ]] && desc="run the selection in $pane (paste and Enter)"
  else
    desc="print the selection"
  fi
  fzx::cb_to _FZX_CB output once "$args"
  close_act="become($_FZX_CB)"
  # enter asks the callback either way: the loop can be turned off (FZX_KEYS[output_loop]) while fzf runs,
  # and then it answers with the closing action, kept here
  fzx::meta_set output_close "$close_act"
  fzx::cb_to _FZX_CB output loop "$args"
  enter_act="transform($_FZX_CB)"
  ((loop)) && desc+=", then reload and stay"
  if ((own_enter)); then
    fzx::meta_set output_enter "$enter_act"
  else
    fzx::_help_drop "$module" enter
    fzx::_help_drop fzx enter
    _FZX_BIND_SCOPE="$module" fzx::bind enter "$enter_act" "$desc"
  fi
  if ((loop)) && [[ -n "${FZX_KEYS[print]:-}" ]]; then
    fzx::_help_drop fzx "${FZX_KEYS[print]}"
    fzx::bind "${FZX_KEYS[print]}" "$close_act" "${desc%, then*} and close"
  elif [[ -n "$pane" && -n "${FZX_KEYS[print]:-}" ]]; then
    fzx::_help_drop fzx "${FZX_KEYS[print]}"
    fzx::bind "${FZX_KEYS[print]}" "$close_act" "$desc and close"
  fi
  [[ -n "${FZX_KEYS[output_target]:-}" ]] &&
    fzx::bind "${FZX_KEYS[output_target]}" "transform($(fzx::cb output target))" "pick the pane enter sends to (tmux's pane numbers)"
  [[ -n "${FZX_KEYS[output_loop]:-}" ]] &&
    fzx::bind "${FZX_KEYS[output_loop]}" "transform($(fzx::cb output loop-toggle))" "keep the list open after enter, or close it (--loop)"
  # the target still there, checked as the cursor moves; appended, as FZX_TRACE's focus callback is. Without
  # a target it is unbound at start (every move would start a callback for nothing) and rebound when the
  # target key picks one (fzx::_output_pane_set); with FZX_TRACE logging focus it stays bound
  fzx::cb_to _FZX_CB output check
  FZX_OPTS+=(--bind "focus:+bg-transform($_FZX_CB)")
  [[ -z "$pane" ]] && ! fzx::_output_focus_traced && FZX_OPTS+=(--bind "start:+unbind(focus)")
  fzx::meta_set enter "$desc"
  # the screen's own, for its callbacks: not exported, so the next screen sets its own
  fzx::meta_set output_newline "${FZX_OUTPUT_NEWLINE:-1}"
  fzx::_output_title_set
}

# fzx::output_title <var>: the border title's mark with --loop: the loop icon (nf-md-infinity; FZX_ICONS=none:
# the word) in FZX_COLORS[title_loop]
fzx::output_title() {
  local _i="" _c="${FZX_COLORS[title_loop]:-}"
  [[ "${FZX_LOOP:-0}" == 1 ]] || { printf -v "$1" '%s' "" && return 0; }
  fzx::require icons
  fzx::icon loop _i
  _i="${_i:-loop}"
  [[ -n "$_c" && -z "${NO_COLOR:+x}" ]] && _i=$'\e['"${_c}m$_i"$'\e[0m'
  printf -v "$1" ' %s' "$_i"
}

# fzx::output_target <var>: the info line's mark with --to: the output icon (nf-md-console_line; none: "to") in
# FZX_COLORS[output_target], then the pane, subdued in FZX_COLORS[output_pane], with "(gone)" when tmux has
# no such pane any more
fzx::output_target() {
  local _i="" _p _c="${FZX_COLORS[output_target]:-}" _pc="${FZX_COLORS[output_pane]:-}"
  [[ -n "${FZX_OUTPUT_PANE:-}" ]] || { printf -v "$1" '%s' "" && return 0; }
  fzx::require icons
  fzx::icon output _i
  _i="${_i:-to}"
  _p="$FZX_OUTPUT_PANE"
  fzx::output_pane_gone "$FZX_OUTPUT_PANE" && _p+=" (gone)"
  if [[ -z "${NO_COLOR:+x}" ]]; then
    [[ -n "$_c" ]] && _i=$'\e['"${_c}m$_i"$'\e[0m'
    [[ -n "$_pc" ]] && _p=$'\e['"${_pc}m$_p"$'\e[0m'
  fi
  printf -v "$1" '%s %s' "$_i" "$_p"
}

# fzx::_output_title_set: the loop mark into meta/title_marks (fzx::session_title appends it, here and on
# the in-place refreshes after a mode or toggle change) and the launch's --border-label made again with it;
# with a target, an --info-command that puts its mark after fzf's info (the target key and a pane found gone
# change it while fzf runs: fzx::_output_pane_set)
fzx::_output_title_set() {
  local _marks _label _i _cmd
  fzx::output_title _marks
  fzx::meta_set title_marks "$_marks"
  fzx::session_title _label
  for ((_i = 0; _i < ${#FZX_OPTS[@]}; _i++)); do
    [[ "${FZX_OPTS[_i]}" == --border-label=* ]] && FZX_OPTS[_i]="--border-label= $_label "
  done
  fzx::_output_info_cmd _cmd
  [[ -z "$_cmd" ]] || FZX_OPTS+=("--info-command=$_cmd")
}

# fzx::output_cb <loop|once> <items TEMPLATE-ARGS... | action NAME ARGS...>: the callback behind those keys.
# items: the rows as accept prints them (meta/accept, fzx::_output_items); action: what the action prints.
# They go to FZX_OUTPUT_PANE, else to the root's out file (the owner prints it). loop prints fzf actions:
# a footer note, then, when it went out, clear-selection and a reload; once prints nothing (fzf is gone).
fzx::output_cb() {
  local how="${1:-}" kind="${2:-}" lines=() tpl="" err rc=0 msg color act reload f close
  shift 2
  fzx::output_state
  # enter with the loop turned off since launch: the closing action, which sends again from become()
  if [[ "$how" == loop && "${FZX_LOOP:-0}" != 1 ]]; then
    fzx::meta_get output_close close && [[ -n "$close" ]] && { printf '%s' "$close" && return 0; }
  fi
  case "$kind" in
    items)
      fzx::meta_get accept tpl || tpl='{}'
      fzx::_output_items lines "$tpl" "$@"
      ;;
    action)
      fzx::require callback
      mapfile -t lines < <(fzx::_cb_action "$@" 2>> "$FZX_LOG_FILE")
      ;;
    *)
      printf 'fzx: output: unknown kind: %s\n' "$kind" >&2
      return 2
      ;;
  esac
  ((${#lines[@]})) || return 0
  err="$FZX_SESSION_DIR/output.$BASHPID"
  if [[ -n "${FZX_OUTPUT_PANE:-}" ]]; then
    local delay=0.3 FZX_OUTPUT_NEWLINE=1
    [[ "$how" == loop ]] && delay=0
    fzx::meta_get output_newline FZX_OUTPUT_NEWLINE || FZX_OUTPUT_NEWLINE=1
    fzx::output_send_pane "$FZX_OUTPUT_PANE" "$delay" "${lines[@]}" 2> "$err" || rc=$?
  else
    fzx::output_file f
    printf '%s\n' "${lines[@]}" >> "$f" 2> "$err" || rc=$?
  fi
  fzx::log info "output $how: ${#lines[@]} line(s) to ${FZX_OUTPUT_PANE:-out} rc=$rc"
  if [[ "$how" != loop ]]; then
    cat -- "$err" >&2 2> /dev/null
    rm -f -- "$err"
    return "$rc"
  fi
  fzx::require config
  [[ -n "${_FZX_CB_CONFIG:-}" ]] || fzx::config_load "$FZX_MODULE_DIR" "$FZX_MODULE"
  if ((rc == 0)); then
    color="${FZX_COLORS[notify_ok]:-}"
    if [[ -n "${FZX_OUTPUT_PANE:-}" ]]; then msg="✓ sent to $FZX_OUTPUT_PANE"; else msg="✓ printed"; fi
    ((${#lines[@]} > 1)) && msg+=" (${#lines[@]})"
  else
    color="${FZX_COLORS[notify_fail]:-}"
    IFS= read -r msg < "$err" || msg="failed"
    msg="✗ $msg"
  fi
  cat -- "$err" >> "$FZX_LOG_FILE" 2> /dev/null || :
  rm -f -- "$err"
  fzx::footer_note "$msg" "$color" act
  if ((rc == 0)); then
    fzx::cb_to _FZX_CB source
    fzx::reload_action "$_FZX_CB" reload
    act+="+clear-selection+$reload"
  elif [[ -n "${FZX_OUTPUT_PANE:-}" ]]; then
    # gone: dropped, as the focus check does; the selection stays, and enter prints it from now on
    fzx::output_pane_gone "$FZX_OUTPUT_PANE" &&
      fzx::_output_pane_set "" "$msg: enter prints now (${FZX_KEYS[output_target]:-the target key} picks another)" "$color" act
  fi
  printf '%s' "$act"
}

# fzx::output_owner_start: the owner, before fzf: --loop without --to collects into the root's out file;
# when fzx's output is not a terminal it is streamed as it comes (tail follows the file until the owner is
# gone, then prints the rest and exits), else printed when fzf closes (fzx::output_owner_end), since lines
# on the terminal now would land on fzf's screen
fzx::output_owner_start() {
  [[ "${FZX_LOOP:-0}" == 1 || -n "${FZX_OUTPUT_PANE:-}" ]] || return 0
  local f="$FZX_SESSIONS_DIR/$_FZX_ROOT_SESSION/out"
  # with --to too: the target can be dropped while fzf runs (found gone), and enter then prints
  : > "$f" || return 0
  [[ "${FZX_LOOP:-0}" == 1 && -z "${FZX_OUTPUT_PANE:-}" ]] || return 0
  [[ -t 1 ]] && return 0
  tail -s 0.1 --pid="$$" -c +1 -f -- "$f" 2> /dev/null &
  disown
  _FZX_OUTPUT_STREAMED=1
}

# fzx::output_owner_end: the owner, after fzf: print what was collected (--loop without --to, or after the
# target was dropped), unless it was streamed
fzx::output_owner_end() {
  [[ -z "${_FZX_OUTPUT_STREAMED:-}" ]] || return 0
  cat -- "$FZX_SESSIONS_DIR/$_FZX_ROOT_SESSION/out" 2> /dev/null || :
}
