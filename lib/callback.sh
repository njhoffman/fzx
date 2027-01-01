#!/usr/bin/env bash
# callback: handlers behind `fzx _cb <verb>`, invoked by fzf binds. Keep the load path minimal:
# preview runs on every focus change, so it loads only log and session.

# fzx::callback <load|source|search|preview|preview2|action|transform|mode|nav|layout|prompt> [args...]
# preview2: the second preview, <module>::preview2 from preview.sh (lib/opts.sh)
# search: source for a live search (a change:reload bind, once per keystroke), its stats row a search event
# transform <name> [args]: <module>::transform from actions.sh, which prints fzf actions
# Handlers describe their stats row in _FZX_STAT=(event count detail [mode]); a preview's is the dispatcher's
# (sampled), and a screen's first load adds a ready row.
fzx::callback() {
  local verb="${1:-}" start end rc
  shift
  _FZX_STAT=()
  fzx::require log session
  fzx::session_attach || fzx::die 2 "callback '$verb' outside a session (FZX_SESSION=${FZX_SESSION:-})"
  fzx::meta_get module FZX_MODULE
  fzx::meta_get module_dir FZX_MODULE_DIR
  fzx::now_ms start

  case "$verb" in
    load) fzx::_cb_load ;;
    source) fzx::_cb_source reload ;;
    search) fzx::_cb_source search ;;
    preview | preview2)
      # (no return here: the stats row is recorded after the case)
      if [[ "${FZX_BORDERLESS:-}" == 1 ]]; then
        # no side border: a column of margin each side, the renderers told of the narrower width
        local _pcols="${FZF_PREVIEW_COLUMNS:-}"
        [[ "$_pcols" =~ ^[0-9]+$ ]] && ((_pcols > 4)) && export FZF_PREVIEW_COLUMNS=$((_pcols - 2))
        if fzx::no_color; then
          fzx::_cb_call preview "$verb" "$@" | fzx::sgr_strip | fzx::sed_lines 's/^/ /'
        else
          fzx::_cb_call preview "$verb" "$@" | fzx::sed_lines 's/^/ /'
        fi
        (exit "${PIPESTATUS[0]}")
      elif fzx::no_color; then
        fzx::_cb_call preview "$verb" "$@" | fzx::sgr_strip
        (exit "${PIPESTATUS[0]}")
      else
        fzx::_cb_call preview "$verb" "$@"
      fi
      ;;
    action)
      # with the terminal (foreground, become), errors belong there: the log hid why an action failed, and
      # would take all a follower like strace prints. Else the log, capped as a source's (FZX_LOG_STDERR_KB)
      if [[ -t 1 ]]; then fzx::_cb_action "$@" 2>&1; else fzx::_cb_action "$@" 2> >(fzx::_cb_stderr); fi
      rc=$?
      # a failure on the terminal is read before fzf comes back over it (once: not if the action paused)
      [[ -e "$FZX_SESSION_DIR/paused.$$" ]] || fzx::pause "$rc"
      rm -f -- "$FZX_SESSION_DIR/paused.$$"
      _FZX_STAT=(action "$(($# > 0 ? $# - 1 : 0))" "${1:-}:$rc")
      (exit "$rc")
      ;;
    transform) fzx::_cb_actions fzx::_cb_call actions transform "$@" ;;
    notify)
      fzx::_cb_actions fzx::_cb_notify "$@"
      rc=$?
      _FZX_STAT=(action "$(($# > 0 ? $# - 1 : 0))" "${1:-}:$_FZX_NOTIFY_RC")
      (exit "$rc")
      ;;
    footer)
      # SEQ (a footer note's number): the change-footer action putting the component line back, or nothing
      # when a later note replaced this one; no SEQ: the line itself (transform-footer)
      fzx::require nav
      if [[ -n "${1:-}" ]]; then fzx::_cb_actions fzx::footer_restore "$1"; else fzx::nav_footer; fi
      ;;
    output)
      # --to / --loop (lib/output.sh): loop answers fzf actions, once runs in become() and prints nothing
      # check (on focus), target and loop-toggle (FZX_KEYS[output_target], [output_loop]) answer actions too
      fzx::require output
      case "${1:-}" in
        loop) fzx::_cb_actions fzx::output_cb "$@" ;;
        check) fzx::_cb_actions fzx::output_check ;;
        target) fzx::_cb_actions fzx::output_pick ;;
        loop-toggle) fzx::_cb_actions fzx::output_loop_toggle ;;
        *) fzx::output_cb "$@" ;;
      esac
      ;;
    mode)
      fzx::require nav
      fzx::_cb_actions fzx::nav_mode "$@"
      ;;
    header)
      fzx::require nav
      fzx::nav_header
      ;;
    toggle)
      fzx::require nav
      fzx::_cb_actions fzx::nav_toggle "$@"
      ;;
    sort)
      fzx::require nav
      fzx::_cb_actions fzx::nav_sort "$@"
      ;;
    scope)
      fzx::require nav
      fzx::_cb_actions fzx::nav_scope "$@"
      ;;
    click)
      fzx::require nav
      fzx::_cb_actions fzx::nav_click
      ;;
    nav)
      fzx::require nav
      fzx::_cb_actions fzx::nav "$@"
      ;;
    trace) fzx::_cb_trace "$@" ;;
    prompt) fzx::_cb_prompt ;;
    layout)
      fzx::require layout
      fzx::_cb_actions fzx::layout "$@"
      ;;
    debug)
      fzx::require debug
      fzx::debug_preview "$@"
      ;;
    # the debug key: the debug page, or the regular preview back when the page shows (FZF_ACTION is its marker,
    # clear-screen: the last action fzf records of the chain, the preview actions aside)
    debug-key)
      local _dbg
      if [[ "${FZF_ACTION:-}" == clear-screen ]]; then
        printf 'refresh-preview+put()'
      else
        printf -v _dbg '%q ' "$FZX_BIN" _cb debug
        printf 'show-preview+clear-screen+preview:%s{}' "$_dbg"
      fi
      ;;
    snapshot)
      fzx::require snapshot
      case "${1:-}" in
        restore) fzx::snap_restore "${2:-}" ;;
        step) fzx::snap_step "${2:-}" ;;
        open) fzx::snap_open "${2:-}" ;;
      esac
      ;;
    *)
      fzx::log error "unknown callback verb: $verb"
      printf 'fzx: unknown callback verb: %s\n' "$verb" >&2
      return 2
      ;;
  esac
  rc=$?

  fzx::now_ms end
  local level=info
  [[ "$verb" == preview || "$verb" == preview2 || "$verb" == trace || "$verb" == prompt ]] && level=debug
  # the target check runs on every cursor move while there is a target
  [[ "$verb" == output && "${1:-}" == check ]] && level=debug
  # and the fit on every query
  [[ "$verb" == layout && "${1:-}" == fit ]] && level=debug
  # ended by a signal: fzf stops what a newer reload or a closed list no longer needs (143: SIGTERM, 129: SIGHUP), and a
  # refresh stopped by fzx::bg_stop ends so too
  case "$rc" in 0) ;; 129 | 143) level=debug ;; *) level=error ;; esac
  # FZX_LOG_ARGS=0: a module whose rows hold private text keeps them out of the log
  fzx::log_args "$@"
  fzx::log "$level" "cb $verb${FZX_LOGGED:+ $FZX_LOGGED} rc=$rc $((end - start))ms"
  # previews: every slow one, and a sample of the rest (they run on every cursor move)
  if [[ "$verb" == preview && "${FZX_STATS:-1}" == 1 ]]; then
    if ((end - start >= ${FZX_STATS_PREVIEW_SLOW_MS:-300})); then
      _FZX_STAT=(preview - slow)
    elif ((${FZX_STATS_PREVIEW_SAMPLE:-5} > 0 && RANDOM % ${FZX_STATS_PREVIEW_SAMPLE:-5} == 0)); then
      _FZX_STAT=(preview - sample)
    fi
  fi
  # a screen's first load: the time from its start to its first rows (ready)
  if [[ "$verb" == load && "${FZX_STATS:-1}" == 1 && ! -e "$FZX_SESSION_DIR/state/ready" ]]; then
    : > "$FZX_SESSION_DIR/state/ready"
    local _st=""
    if fzx::meta_get started_ms _st && [[ "$_st" =~ ^[0-9]+$ ]] && ((${#_FZX_STAT[@]})); then
      local -a _keep=("${_FZX_STAT[@]}")
      fzx::require stats
      fzx::session_modes
      fzx::session_mode FZX_MODE
      fzx::stat ready "$((end - _st))" - first
      _FZX_STAT=("${_keep[@]}")
    fi
  fi
  if ((${#_FZX_STAT[@]})); then
    fzx::require stats
    # FZX_MODE inherited from fzf's environment goes stale after an in-place mode switch: resolve it,
    # unless the handler names the mode the event belongs to (_FZX_STAT[3])
    # (the mode alone: fzx::_cb_mode would load the components table for toggles and sort, which the row lacks)
    if [[ -n "${_FZX_STAT[3]:-}" ]]; then
      FZX_MODE="${_FZX_STAT[3]}"
    else
      fzx::session_modes
      fzx::session_mode FZX_MODE
    fi
    fzx::stat "${_FZX_STAT[0]}" "$((end - start))" "${_FZX_STAT[1]}" "${_FZX_STAT[2]}"
  fi
  return "$rc"
}

# fzx::_cb_prompt: the loaded prompt of the current mode (fzx::_prompt_binds wrote one per mode), for
# load's transform-prompt; reads two files, no config
fzx::_cb_prompt() {
  local mode="" prompt=""
  fzx::session_modes
  fzx::session_mode mode
  fzx::meta_get "prompt.$mode" prompt || return 0
  printf '%s' "$prompt"
}

# fzx::_cb_actions <handler> [args...]: run a handler whose stdout is fzf actions, logging what it
# returns (debug level) so the actions fzf receives can be inspected with `fzx debug tail`
# (through a file, not $(...): the handler must run in this shell so the _FZX_STAT it sets survives; removed
# while open, before the handler runs, since fzf may kill it at any point)
fzx::_cb_actions() {
  local _out="" _rc _w _r _file="$FZX_SESSION_DIR/actions.$BASHPID"
  # shellcheck disable=SC2094  # the file is read once its writer is done
  exec {_w}> "$_file" {_r}< "$_file"
  rm -f -- "$_file"
  # stderr first: a process substitution after the other would have the copy of fzf's pipe bash keeps to restore
  "$@" 2> >(exec {_w}>&- {_r}<&-; fzx::_cb_stderr) 1>&"$_w"
  _rc=$?
  exec {_w}>&-
  IFS= read -r -d '' -u "$_r" _out || :
  exec {_r}<&-
  # FZX_LOG_ARGS=0: their names alone, in a module whose rows hold private text
  if [[ ("${FZX_LOG_ARGS:-1}" == 0 || "${_FZX_PRIVATE:-0}" == 1) && -n "$_out" ]]; then
    fzx::log debug "actions: ${_out%%[(:]*}..."
  else
    fzx::log debug "actions: ${_out:-<none>}"
  fi
  printf '%s' "$_out"
  return "$_rc"
}

# current mode into FZX_MODE (exported, so the source sees it)
fzx::_cb_mode() {
  fzx::session_modes
  fzx::session_mode FZX_MODE
  export FZX_MODE
  # toggles and sort ride along with the mode
  fzx::require components
  local _modes=("${FZX_MODES[@]}")
  fzx::comp_load_session
  FZX_MODES=("${_modes[@]}")
  fzx::comp_current
}

# fzx::_cb_persist <var>: the module's persist policy for the current mode. A mode flagged nopersist (its rows
# follow the query, files:grep; or change under it, browser:tabs) is none: a cache keyed without the query would
# serve one query's rows under another, and each reload fzf kills would leave a partial copy behind
fzx::_cb_persist() {
  local _p _f=""
  fzx::meta_get persist _p || _p=session
  # piped lines are read straight through, as they come: a stream (tail -f) never ends
  fzx::require stdin
  fzx::stdin_on && _p=none
  if [[ "$_p" != none ]] && fzx::comp_field mode "$FZX_MODE" flags _f 2> /dev/null && [[ ",$_f," == *,nopersist,* ]]; then
    _p=none
  fi
  printf -v "$1" '%s' "$_p"
}

# serve cached data for the current mode when present (session cache, then the persistent cache for
# cache:<ttl> modules), otherwise run the source. persist=none always runs the source.
fzx::_cb_load() {
  local data persist view
  fzx::_cb_mode
  # an action flagged reload or restart asked for fresh data (nav restart, the actions menu)
  if [[ -f "$FZX_SESSION_DIR/state/fresh" ]]; then
    rm -f -- "$FZX_SESSION_DIR/state/fresh"
    fzx::_cb_source reload
    return
  fi
  fzx::_cb_persist persist
  fzx::data_key view
  fzx::data_path data "$view"
  if [[ "$persist" != none && -f "$data" ]]; then
    fzx::log debug "load: cache hit $data"
    _FZX_STAT=(cache "$(fzx::_cb_lines "$data")" session)
    cat -- "$data"
    return
  fi
  if [[ "$persist" == cache:* ]] && fzx::_cb_persistent_load "$persist" "$data"; then
    return
  fi
  fzx::_cb_source miss
}

# fzx::_cb_count: count the items on stdin: lines, or NULs for a module with FZX_READ0 (meta/read0)
fzx::_cb_count() {
  local _r=0
  fzx::meta_get read0 _r 2> /dev/null || _r=0
  if [[ "$_r" == 1 ]]; then
    tr -cd '\0' | wc -c
  else
    wc -l
  fi
}

# fzx::_cb_header_row: the first item on stdin into state/header_row, for a click on a column (fzx::_nav_header_row);
# the rest is read too, so the tee writing to it lives on
fzx::_cb_header_row() {
  local _r=0 _row="" _d=$'\n'
  fzx::meta_get read0 _r 2> /dev/null || _r=0
  [[ "$_r" == 1 ]] && _d=""
  IFS= read -r -d "$_d" _row || :
  [[ -n "$_row" ]] && fzx::state_set header_row "$_row"
  command cat > /dev/null
}

# fzx::_cb_rows: the module's source with the session's arguments, or for piped lines (lib/stdin.sh) those lines
# through the module's <module>::stdin_rows
fzx::_cb_rows() {
  fzx::require stdin
  if fzx::stdin_on; then
    fzx::stdin_source
  elif fzx::no_color; then
    # NO_COLOR, for every module at once (fzx::sgr_strip)
    "$FZX_MODULE::source" "${FZX_ARGS[@]}" | fzx::sgr_strip
    return "${PIPESTATUS[0]}"
  else
    "$FZX_MODULE::source" "${FZX_ARGS[@]}"
  fi
}

# fzx::_cb_fit_tee: the source's rows measured (fzx::fit_measure) and the measurement used as soon as it can be made,
# not when the source ends (a stream never does): at its end, at FZX_POPUP_FIT_SAMPLE rows, or when no row has
# come for FZX_POPUP_FIT_WAIT_MS once the first has (a stream that pauses). The rest is read away, so the tee
# feeding it keeps going.
fzx::_cb_fit_tee() {
  local max="${FZX_POPUP_FIT_SAMPLE:-100}" ms="${FZX_POPUP_FIT_WAIT_MS:-500}" r=0 d=$'\n' row rows=() t
  [[ "$max" =~ ^[1-9][0-9]*$ ]] || max=100
  [[ "$ms" =~ ^[0-9]+$ ]] || ms=500
  printf -v t '%d.%03d' $((ms / 1000)) $((ms % 1000))
  fzx::meta_get read0 r 2> /dev/null || :
  [[ "$r" == 1 ]] && d=""
  # the first row may take as long as the source needs
  if IFS= read -r -d "$d" row || [[ -n "$row" ]]; then
    rows+=("$row")
    while ((${#rows[@]} < max)) && IFS= read -r -t "$t" -d "$d" row; do
      rows+=("$row")
    done
  fi
  if [[ "$r" == 1 ]]; then
    fzx::fit_measured "$( ((${#rows[@]})) && printf '%s\0' "${rows[@]}" | fzx::fit_measure)"
  else
    fzx::fit_measured "$( ((${#rows[@]})) && printf '%s\n' "${rows[@]}" | fzx::fit_measure)"
  fi
  command cat > /dev/null
}

# item count of a file for stats; skipped (and not forked) when stats are off
fzx::_cb_lines() {
  local n=-
  [[ "${FZX_STATS:-1}" == 1 ]] && n="$(fzx::_cb_count < "$1")" && n="${n// /}"
  printf '%s' "$n"
}

# fzx::_cb_persistent_path <var>: persistent cache file for this module, args, cwd and mode
fzx::_cb_persistent_path() {
  local _key=""
  fzx::meta_get cache_key _key || return 1
  local _view
  fzx::data_key _view
  # rows without colors apart from the colored ones
  fzx::no_color && _view+="!plain"
  printf -v "$1" '%s/%s/%s/%s' "$FZX_CACHE_DIR" "$FZX_MODULE" "$_key" "$_view"
}

# fzx::_cb_persistent_load <policy> <session data path>: serve a fresh persistent entry, seeding the session cache
fzx::_cb_persistent_load() {
  local ttl file mtime age
  fzx::persist_ttl "$1" ttl || return 1
  fzx::_cb_persistent_path file || return 1
  [[ -f "$file" ]] || return 1
  mtime="$(stat -c %Y -- "$file")" || return 1
  age=$((EPOCHSECONDS - mtime))
  if ((age >= ttl)); then
    fzx::log debug "load: persistent cache expired age=${age}s ttl=${ttl}s"
    return 1
  fi
  cp -f -- "$file" "$2"
  fzx::log info "load: persistent cache hit age=${age}s ttl=${ttl}s"
  _FZX_STAT=(cache "$(fzx::_cb_lines "$2")" persistent)
  cat -- "$2"
}

# fzx::freeze_rows: the source's rows, the display field (meta/freeze) cut where FZX_FREEZE_COL[S] says into
# what stays and the rest, which goes last on the row so that no other field moves. The space at the cut goes:
# the tab between them takes its column. Colors do not count as columns.
fzx::freeze_rows() {
  local _k="" _spec
  fzx::meta_get freeze _k 2> /dev/null || :
  [[ -n "$_k" ]] || { command cat; return; }
  _spec="${FZX_FREEZE_COLS[$FZX_MODE]:-${FZX_FREEZE_COL:-gap}}"
  LC_ALL=C.UTF-8 awk -F'\t' -v OFS='\t' -v k="$_k" -v spec="$_spec" '
    # the column of the space to replace in the plain text, 0 for none
    function target(p,  tail, j) {
      # a gap: its last space, so the frozen part keeps its padding and rows stay aligned while scrolled
      if (spec == "gap") return match(p, /[^ ]  +/) ? RSTART + RLENGTH - 1 : 0
      if (spec == "gap2") {
        if (!match(p, /[^ ]  +/)) return 0
        j = RSTART + RLENGTH - 1; tail = substr(p, j + 1)
        return match(tail, /[^ ]  +/) ? j + RSTART + RLENGTH - 1 : 0
      }
      # a mark of the source: the no-break space it drew there (two bytes to an awk that counts bytes)
      if (spec == "nbsp") return index(p, "\302\240")
      if (spec == "word") return match(p, /[^ ] /) ? RSTART + 1 : 0
      if (spec ~ /^[0-9]+$/) {
        tail = substr(p, spec + 1); j = index(tail, " ")
        return j ? spec + j : 0
      }
      return 0
    }
    # where column t of the plain text is in the raw text
    function raw(s, t,  pos, seen, gap) {
      pos = 1; seen = 0
      while (match(substr(s, pos), /\033\[[0-9;:]*[A-Za-z]/)) {
        gap = RSTART - 1
        if (seen + gap >= t) break
        seen += gap; pos += gap + RLENGTH
      }
      return pos + t - seen - 1
    }
    {
      for (i = NF + 1; i <= k; i++) $i = ""
      s = $k; p = s; gsub(/\033\[[0-9;:]*[A-Za-z]/, "", p)
      rest = ""
      if ((t = target(p))) { o = raw(s, t); $k = substr(s, 1, o - 1); rest = substr(s, o + (spec == "nbsp" ? length("\302\240") : 1)) }
      print $0, rest
      fflush()
    }'
}

# fzx::_cb_stderr: a callback's error output (stdin) into the log, under a line that says whose it is: the first
# FZX_LOG_STDERR_KB, then how many lines were left out, so that one that repeats itself for ever does not push
# everything else out of it; with a file, its first line goes there too (a failing source's footer note). Costs a
# read when there is none
fzx::_cb_stderr() {
  local line="" n
  # a process substitution has its parent's descriptors: no pipe of fzf's or a caller's is to wait for this, which
  # reads for as long as a process the callback left running has the other end
  exec > /dev/null 2>&1 3>&-
  IFS= read -r line || [[ -n "$line" ]] || return 0
  [[ -n "${1:-}" ]] && printf '%s\n' "$line" > "$1"
  fzx::log warn "stderr of $FZX_MODULE${FZX_MODE:+:$FZX_MODE}:"
  { printf '%s\n' "$line"; head -c "$((${FZX_LOG_STDERR_KB:-64} * 1024))"; } >> "$FZX_LOG_FILE"
  n="$(wc -l)"
  ((n == 0)) || fzx::log warn "stderr of $FZX_MODULE${FZX_MODE:+:$FZX_MODE}: ${n// /} more lines left out"
}

# fzx::_cb_source_note <rc> <err file>: a source that failed says why in the footer, "✗ " and the first line it
# wrote to stderr (else its exit status), for four times FZX_NOTIFY_SECONDS: fzf shows an empty list and
# "[Command failed: ...]" otherwise. Posted to fzf's socket from the background, once the reload is over and the
# stderr reader has written the line; nothing to do (but the file) for one that did not fail
fzx::_cb_source_note() {
  local rc="$1" err="$2" sock="$FZX_SESSION_DIR/fzf.sock"
  if ((rc == 0)) || [[ ! -S "$sock" ]]; then
    rm -f -- "$err"
    return 0
  fi
  (
    exec > /dev/null 2>&1 3>&- < /dev/null
    local line="" i act
    for ((i = 0; i < 20; i++)); do [[ -s "$err" ]] && break; sleep 0.05; done
    IFS= read -r line < "$err" || :
    rm -f -- "$err"
    line="$(fzx::glyphs_plain <<< "$line" 2> /dev/null || printf '%s' "$line")"
    FZX_NOTIFY_SECONDS=$((${FZX_NOTIFY_SECONDS:-2} * 4)) fzx::note_fail "${FZX_MODE:+$FZX_MODE: }${line:-the list failed (exit $rc)}" act
    command curl -s -m 2 --unix-socket "$sock" -X POST http://localhost --data-binary "$act"
  ) &
}

# fzx::_cb_sweep <path prefix>...: remove PREFIX.PID files whose process is gone. fzf kills the previous search
# or reload (every keystroke, with live search) before it removes its count, error and cache files
fzx::_cb_sweep() {
  local _p _f _pid
  [[ -d /proc/self ]] || return 0
  for _p in "$@"; do
    for _f in "$_p".*; do
      _pid="${_f##*.}"
      [[ "$_pid" =~ ^[0-9]+$ && ! -d "/proc/$_pid" ]] && rm -f -- "$_f"
    done
  done
  return 0
}

# fzx::_cb_source <miss|reload|search>: run the module source, streaming to fzf while writing the cache;
# the cache is only replaced on success. A search's row is its own event, so the source stats count loads.
fzx::_cb_source() {
  local why="${1:-reload}" data tmp rc lines persist file view event=source err="$FZX_SESSION_DIR/source_err.$BASHPID"
  [[ "$why" == search ]] && event=search why=-
  fzx::_cb_import source source || return
  fzx::_cb_mode
  fzx::_cb_persist persist
  fzx::session_args
  fzx::_cb_sweep "$FZX_SESSION_DIR/source_err" "$FZX_SESSION_DIR/count"

  if [[ "$persist" == none ]]; then
    # output streams straight to fzf (fd 3); tee hands a copy to wc for the stats row's line count. The source
    # runs without fd 3: a watcher it leaves running (todos, sandbox, bluetooth) would otherwise hold fzf's
    # pipe open, so the reload never ends and load (the loaded prompt) never comes
    local count="$FZX_SESSION_DIR/count.$BASHPID"
    # a popup sized to its rows (lib/fit.sh) measures them on the way
    fzx::require fit
    if fzx::fit_on; then
      { fzx::_cb_rows 2> >(fzx::_cb_stderr "$err") 3>&- | fzx::freeze_rows | fzx::tee /dev/fd/3 >(fzx::_cb_header_row) >(fzx::_cb_fit_tee) | fzx::_cb_count > "$count"; } 3>&1
    else
      { fzx::_cb_rows 2> >(fzx::_cb_stderr "$err") 3>&- | fzx::freeze_rows | fzx::tee /dev/fd/3 >(fzx::_cb_header_row) | fzx::_cb_count > "$count"; } 3>&1
    fi
    rc="${PIPESTATUS[0]}"
    lines=-
    [[ -s "$count" ]] && read -r lines < "$count"
    rm -f -- "$count"
    ((rc == 0)) || fzx::log error "source failed mode=$FZX_MODE rc=$rc"
    if ((rc == 0)); then _FZX_STAT=("$event" "${lines// /}" "$why"); else _FZX_STAT=("$event" - "fail:$rc"); fi
    fzx::_cb_source_note "$rc" "$err"
    return "$rc"
  fi

  fzx::data_key view
  fzx::data_path data "$view"
  fzx::_cb_sweep "$data"
  tmp="$data.$BASHPID"
  fzx::require fit
  if fzx::fit_on; then
    fzx::_cb_rows 2> >(fzx::_cb_stderr "$err") | fzx::freeze_rows | fzx::tee -- "$tmp" >(fzx::_cb_fit_tee)
  else
    fzx::_cb_rows 2> >(fzx::_cb_stderr "$err") | fzx::freeze_rows | fzx::tee -- "$tmp"
  fi
  # the source's status, else the first of the others to fail: tee (a full disk) leaves the rows cut short
  local ps=("${PIPESTATUS[@]}")
  rc="${ps[0]}"
  ((rc)) || rc="${ps[1]}"
  ((rc)) || rc="${ps[2]}"
  if ((rc != 0)); then
    rm -f -- "$tmp"
    fzx::log error "source failed mode=$FZX_MODE rc=$rc, cache kept"
    _FZX_STAT=("$event" - "fail:$rc")
    fzx::_cb_source_note "$rc" "$err"
    return "$rc"
  fi
  if ! mv -f -- "$tmp" "$data"; then
    rm -f -- "$tmp"
    return 1
  fi
  fzx::_cb_source_note 0 "$err"
  lines="$(fzx::_cb_count < "$data")"
  fzx::log info "source: mode=$FZX_MODE ${lines// /} lines"
  _FZX_STAT=("$event" "${lines// /}" "$why")

  if [[ "$persist" == cache:* ]] && fzx::_cb_persistent_path file; then
    local ptmp=""
    if ! { mkdir -p -- "${file%/*}" && fzx::mktemp ptmp && cp -f -- "$data" "$ptmp" && mv -f -- "$ptmp" "$file"; }; then
      [[ -n "$ptmp" ]] && rm -f -- "$ptmp"
      fzx::log warn "could not write persistent cache $file"
    fi
  fi
  return 0
}

# fzx::_cb_trace <event>: log an fzf event with what fzf exports about it (FZX_TRACE); prints no action
fzx::_cb_trace() {
  fzx::log_args "${FZF_QUERY@Q}"
  fzx::log info "event ${1:-?} query=$FZX_LOGGED pos=${FZF_POS:-} matches=${FZF_MATCH_COUNT:-}/${FZF_TOTAL_COUNT:-}" \
    "selected=${FZF_SELECT_COUNT:-} size=${FZF_COLUMNS:-}x${FZF_LINES:-} key=${FZF_KEY:-} action=${FZF_ACTION:-}"
}

# fzx::_cb_action <name> [args...]: an action row of the table (confirm first when flagged; built-ins from
# lib/builtin.sh), or a name the module's actions.sh handles without a row
fzx::_cb_action() {
  local name="${1:-}" flags="" desc="" i named=()
  # what a confirm names in place of the arguments (lib/actions.sh): not for the action
  for ((i = 2; i <= $#; i++)); do
    [[ "${!i}" == "$FZX_CONFIRM_SEP" ]] && { named=("${@:i+1}"); set -- "${@:1:i-1}"; break; }
  done
  fzx::require components
  fzx::comp_load_session
  if fzx::comp_field action "$name" flags flags; then
    fzx::comp_field action "$name" description desc
    [[ "$desc" == - ]] && desc=""
    # a description with a part per mode: the current mode's; with none for it, the action is not for this mode
    if [[ "$desc" =~ ^[A-Za-z0-9_-]+(,\ ?[A-Za-z0-9_-]+)*:\  ]]; then
      local mode="" modes=() row
      fzx::state_get mode mode 2> /dev/null || mode=""
      while IFS=$'\t' read -r _ row _; do modes+=("$row"); done < <(fzx::comp_rows mode)
      if ((${#modes[@]})) && ! fzx::mode_desc "$desc" "$mode" desc "${modes[@]}"; then
        fzx::log info "action $name: not for mode $mode"
        printf '%s: not in %s\n' "$name" "$mode" >&2
        return 2
      fi
    fi
    if [[ ",$flags," == *,confirm,* ]]; then
      fzx::require builtin
      # the selection only: module args before a "--" are not what is acted on
      local shown=("${@:2}") text=""
      for ((i = ${#shown[@]} - 1; i >= 0; i--)); do
        [[ "${shown[i]}" == -- ]] && { shown=("${shown[@]:i+1}"); break; }
      done
      # (rows without the field named: the arguments after all)
      [[ -z "${named[*]//[[:space:]]/}" ]] || shown=("${named[@]}")
      fzx::confirm_items text "${shown[@]}"
      if ! fzx::confirm "${desc:-$name}" "$text"; then
        fzx::log info "action $name: not confirmed"
        return 0
      fi
    fi
    if [[ ",$flags," == *,builtin,* ]]; then
      fzx::require builtin
      fzx::_cb_mode
      export FZX_MODULE FZX_MODULE_DIR
      fzx::builtin "$@"
      return
    fi
  elif [[ "$name" == copy || "$name" == copy-line ]]; then
    # the menus switch the rows off and keep the keys (lib/opts.sh)
    fzx::require builtin
    fzx::_cb_mode
    export FZX_MODULE FZX_MODULE_DIR
    fzx::builtin "$@"
    return
  fi
  fzx::_cb_call actions action "$@"
}

# fzx::_cb_notify <action> [args...]: run the action (its output discarded), then show what happened in the
# footer for FZX_NOTIFY_SECONDS and put the component line back (`fzx _cb footer SEQ`, from the state then)
fzx::_cb_notify() {
  local name="${1:-}" err="$FZX_SESSION_DIR/notify.$BASHPID" line="" desc="" msg color items=("${@:2}") shown=() i act
  fzx::_cb_action "$@" > /dev/null 2> "$err"
  _FZX_NOTIFY_RC=$?
  # what the note names in place of the arguments (FZX_NOTE_ITEMS_FOR): the display, its padding taken out
  for ((i = 0; i < ${#items[@]}; i++)); do
    [[ "${items[i]}" == "$FZX_CONFIRM_SEP" ]] || continue
    shown=("${items[@]:i+1}") items=("${items[@]:0:i}")
    break
  done
  # the selection only: module args before a "--" are not what was acted on
  for ((i = ${#items[@]} - 1; i >= 0; i--)); do
    [[ "${items[i]}" == -- ]] && { items=("${items[@]:i+1}"); break; }
  done
  fzx::require config
  [[ -n "${_FZX_CB_CONFIG:-}" ]] || fzx::config_load "$FZX_MODULE_DIR" "$FZX_MODULE"
  if ((_FZX_NOTIFY_RC == 0)); then
    color="${FZX_COLORS[notify_ok]:-}"
    if [[ "$name" == copy || "$name" == copy-line ]]; then
      # the icon and "copied" in the color, what was copied as it is (cut here: escapes count in the note's length)
      local icon what
      fzx::require icons
      fzx::icon copied icon
      if ((${#items[@]} == 1)); then
        what="${items[0]//[$'\n\t\r']/ }"
        if [[ -n "${shown[*]//[[:space:]]/}" ]]; then
          read -r -d '' -a shown <<< "${shown[0]}" || :
          what="${shown[*]}"
        fi
        ((${#what} > 100)) && what="${what:0:99}…"
      else
        what="${#items[@]} items"
      fi
      if [[ -n "$color" && -z "${NO_COLOR:+x}" ]]; then
        msg=$'\e[1;'"${color}m${icon:+$icon }copied"$'\e[0m  '"$what"
      else
        msg="${icon:+$icon }copied  $what"
      fi
      color=""
    else
      fzx::comp_field action "$name" description desc || desc=""
      [[ "$desc" == - ]] && desc=""
      # a mode-scoped description: the current mode's part
      local mode="" modes=() row
      fzx::state_get mode mode 2> /dev/null || mode=""
      while IFS=$'\t' read -r _ row _; do modes+=("$row"); done < <(fzx::comp_rows mode)
      ((${#modes[@]})) && { fzx::mode_desc "$desc" "$mode" desc "${modes[@]}" || :; }
      desc="${desc:-$name}"
      msg="✓ $desc"
      ((${#items[@]} > 1)) && msg+=" (${#items[@]})"
    fi
  else
    color="${FZX_COLORS[notify_fail]:-}"
    IFS= read -r line < "$err" || :
    msg="✗ $name failed${line:+: $line}"
  fi
  # into the log capped as a source's stderr (FZX_LOG_STDERR_KB); a subshell: the reader rebinds its descriptors
  (fzx::_cb_stderr < "$err") 2> /dev/null || :
  rm -f -- "$err"
  fzx::log_args "$msg"
  fzx::log info "notify $name rc=$_FZX_NOTIFY_RC: $FZX_LOGGED"
  fzx::footer_note "$msg" "$color" act
  # a background action (lib/actions.sh) reloads or restarts only now that it is done
  local flags="" pre="" post=""
  fzx::comp_field action "$name" flags flags 2> /dev/null || flags=""
  if [[ ",$flags," == *,background,* ]]; then
    if [[ ",$flags," == *,restart,* ]]; then
      post="+transform($(fzx::cb nav restart))"
    elif [[ ",$flags," == *,reload,* ]]; then
      fzx::reload_action "$(fzx::cb source)" pre
      pre+="+"
    fi
  fi
  printf '%s%s%s' "$pre" "$act" "$post"
}

# fzx::footer_note <message> <color> <var>: the fzf actions that show MESSAGE in the footer for
# FZX_NOTIFY_SECONDS, then put the component line back (`fzx _cb footer SEQ`, from the state then). Each note
# writes an id of its own to meta/footer_seq (the time and its process: two notes at once never share one, as a
# counter read and written back could), and only the latest note's timer restores the line, so a second note
# within the time stays its full time. No bg-cancel: it would also drop every other pending background
# result (a module's refresh reload).
fzx::footer_note() {
  local _msg="$1" _color="$2" _act _seq=""
  # one line, short enough for the footer, no characters that end the action
  _msg="${_msg//[$'\n\t\r']/ }"
  ((${#_msg} > 120)) && _msg="${_msg:0:119}…"
  [[ -n "$_color" && -z "${NO_COLOR:+x}" ]] && _msg=$'\e['"${_color}m$_msg"$'\e[0m'
  fzx::require opts
  fzx::action_arg change-footer "$_msg" _act || _act="change-footer(${_msg//[()]/})"
  if [[ -n "${FZX_SESSION_DIR:-}" && -d "$FZX_SESSION_DIR/meta" ]]; then
    _seq="${EPOCHREALTIME/[.,]/}-$BASHPID"
    fzx::meta_set footer_seq "$_seq"
  fi
  printf -v "$3" '%s+bg-transform(sleep %s; %s)' "$_act" "${FZX_NOTIFY_SECONDS:-2}" "$(fzx::cb footer ${_seq:+"$_seq"})"
}

# fzx::note_ok <message> <var>, fzx::note_fail <message> <var>: a footer note (fzx::footer_note) marked as the
# notify flag's are, "✓ " in the ok color, "✗ " in the failure color, so a module's own notes read the same
fzx::note_ok() { fzx::footer_note "✓ $1" "${FZX_COLORS[notify_ok]:-}" "$2"; }
fzx::note_fail() { fzx::footer_note "✗ $1" "${FZX_COLORS[notify_fail]:-}" "$2"; }

# fzx::footer_restore <seq>: change-footer back to the component line, when note SEQ is still the latest
fzx::footer_restore() {
  local seq line
  fzx::meta_get footer_seq seq || seq=""
  [[ "$seq" == "$1" ]] || return 0
  line="$(fzx::nav_footer)"
  fzx::require opts
  fzx::action_arg change-footer "$line" seq || seq="change-footer(${line//[()]/})"
  printf '%s' "$seq"
}

# fzx::_cb_call <script> <function> [args...]
fzx::_cb_call() {
  local script="$1" fn="$2"
  shift 2
  fzx::_cb_import "$script" "$fn" || return
  fzx::_cb_mode
  "$FZX_MODULE::$fn" "$@"
}

# fzx::_cb_import <script> <function>: source <module_dir>/<script>.sh and check <module>::<function>.
# Module code may read config (keys, colors, its own settings), so it is loaded first; this is the only
# config cost on the callback path, a few small files.
fzx::_cb_import() {
  local file="$FZX_MODULE_DIR/$1.sh"
  if [[ -z "${_FZX_CB_CONFIG:-}" ]]; then
    fzx::require config
    fzx::config_load "$FZX_MODULE_DIR" "$FZX_MODULE"
    _FZX_CB_CONFIG=1
  fi
  # shellcheck source=/dev/null
  [[ -f "$file" ]] && source "$file"
  if ! declare -F "$FZX_MODULE::$2" > /dev/null; then
    fzx::log error "$FZX_MODULE::$2 not defined (expected in $file)"
    printf 'fzx: %s::%s not defined (expected in %s)\n' "$FZX_MODULE" "$2" "$file" >&2
    return 127
  fi
}
