#!/usr/bin/env bash
# debug: inspect sessions and follow the log.

# fzx::debug_main <ls | tail [sid] | attach [sid] | state [sid] [limit] | send <action> [sid]>
fzx::debug_main() {
  local cmd="${1:-}"
  shift
  case "$cmd" in
    ls) fzx::_debug_ls ;;
    tail) fzx::_debug_tail "$@" ;;
    attach) fzx::_debug_attach "$@" ;;
    state) fzx::_debug_state "$@" ;;
    send) fzx::_debug_send "$@" ;;
    *)
      # the page from the help's spec (lib/help.sh), after what was wrong
      [[ -n "$cmd" ]] && printf 'fzx: debug: no such command: %s\n' "$cmd" >&2
      fzx::require help
      fzx::help_page "fzx debug" >&2
      return 2
      ;;
  esac
}

# fzx::_debug_sock <var> [sid]: socket of the given session, or of the newest session whose fzf
# answers (sessions navigated away from are no longer listening)
fzx::_debug_sock() {
  local _sid="${2:-}" _dir _best="" _best_ms=0 _ms
  command -v curl > /dev/null || fzx::die 1 "debug: curl is required to talk to fzf's --listen socket"
  if [[ -n "$_sid" ]]; then
    [[ -S "$FZX_SESSIONS_DIR/$_sid/fzf.sock" ]] || fzx::die 2 "no listening fzf for session: $_sid"
    printf -v "$1" '%s' "$FZX_SESSIONS_DIR/$_sid/fzf.sock"
    return
  fi
  for _dir in "$FZX_SESSIONS_DIR"/*/; do
    _dir="${_dir%/}"
    [[ -S "$_dir/fzf.sock" ]] || continue
    command curl -s -m 1 --unix-socket "$_dir/fzf.sock" 'http://localhost?limit=0' > /dev/null 2>&1 || continue
    _ms=0
    fzx::_kv_get "$_dir/meta/started_ms" _ms || :
    if ((_ms >= _best_ms)); then
      _best="$_dir" _best_ms="$_ms"
    fi
  done
  [[ -n "$_best" ]] || fzx::die 2 "no running fzx session is listening"
  printf -v "$1" '%s' "$_best/fzf.sock"
}

# GET the state (limit = number of matches included)
fzx::_debug_get() {
  command curl -s -m 2 --unix-socket "$1" "http://localhost?limit=${2:-10}"
}

# POST an action; fzf answers nothing on success and an error text otherwise
fzx::_debug_post() {
  local out
  out="$(command curl -s -m 2 -w '\n%{http_code}' --unix-socket "$1" -X POST http://localhost --data-binary "$2")" || {
    printf 'fzx: fzf is not answering on %s\n' "$1" >&2
    return 1
  }
  local code="${out##*$'\n'}" body="${out%$'\n'*}"
  body="${body%$'\n'}"
  if [[ "$code" != 200 ]]; then
    printf 'fzf: %s\n' "${body:-HTTP $code}" >&2
    return 1
  fi
}

# human-readable state: jq when available, raw JSON otherwise
fzx::_debug_show() {
  if command -v jq > /dev/null; then
    jq -r '"query     \(.query | @json)",
           "position  \(.position)   matches \(.matchCount)/\(.totalCount)   selected \(.selected | length)   reading \(.reading)   progress \(.progress // "-")",
           (if (.selected | length) > 0 then "selected", (.selected[] | "  \(.index)\t\(.text)") else empty end),
           "current   \(.current.text // "-")",
           (if (.matches | length) > 0 then "matches" else empty end),
           (.matches[] | "  \(.index)\t\(.text)")'
  else
    cat
    printf '\n'
  fi
}

fzx::_debug_state() {
  local sid="" limit=10 sock
  [[ "${1:-}" =~ ^[0-9]+$ ]] && limit="$1" && shift
  sid="${1:-}"
  [[ "${2:-}" =~ ^[0-9]+$ ]] && limit="$2"
  fzx::_debug_sock sock "$sid"
  fzx::_debug_get "$sock" "$limit"
  printf '\n'
}

fzx::_debug_send() {
  if [[ -z "${1:-}" ]]; then
    printf 'fzx: debug send: no ACTION\n' >&2
    fzx::require help
    fzx::help_page "fzx debug send" >&2
    return 2
  fi
  local sock
  fzx::_debug_sock sock "${2:-}"
  fzx::_debug_post "$sock" "$1"
}

# interactive: built-ins below, anything else is sent to fzf as an action
fzx::_debug_attach() {
  local sock line sid label="" module="" mode="" json n
  fzx::_debug_sock sock "${1:-}"
  sid="${sock%/fzf.sock}"
  fzx::_kv_get "$sid/meta/module" module || :
  fzx::_kv_get "$sid/state/mode" mode || :
  sid="${sid##*/}"
  label="$module${mode:+:$mode}"
  printf 'attached to %s (%s); "help" for commands, ctrl-d to leave\n' "$sid" "$label"
  HISTFILE="$FZX_STATE_DIR/debug_history"
  history -r "$HISTFILE" 2> /dev/null
  while IFS= read -r -e -p "fzx[$label]> " line; do
    [[ -n "$line" ]] || continue
    history -s -- "$line"
    case "$line" in
      quit | exit | q) break ;;
      help | '?')
        cat << 'EOF2'
  state [N]     query, position, counts, current item and the first N matches (default 10)
  raw [N]       the same as JSON
  quit          leave (fzf keeps running)
  <action>      anything else is sent to fzf as an action, e.g. reload(seq 10), change-query(foo),
                down+toggle, preview(date), change-prompt(> ), accept (see fzf --man, AVAILABLE ACTIONS)
EOF2
        ;;
      state | 'state '*)
        n="${line#state}"
        json="$(fzx::_debug_get "$sock" "${n// /}")" || { printf 'fzf is not answering\n'; continue; }
        printf '%s' "$json" | fzx::_debug_show
        ;;
      raw | 'raw '*)
        n="${line#raw}"
        fzx::_debug_get "$sock" "${n// /}"
        printf '\n'
        ;;
      *) fzx::_debug_post "$sock" "$line" && printf 'ok\n' ;;
    esac
  done
  history -w "$HISTFILE" 2> /dev/null
  return 0
}

fzx::_debug_ls() {
  local dir sid module mode parent owner cwd status
  printf '%-28s %-16s %-28s %-8s %-6s %s\n' SESSION MODULE PARENT OWNER STATUS CWD
  for dir in "$FZX_SESSIONS_DIR"/*/; do
    [[ -d "$dir/meta" ]] || continue
    sid="${dir%/}"
    sid="${sid##*/}"
    module="" mode="" parent="" owner="" cwd=""
    fzx::_kv_get "$dir/meta/module" module
    fzx::_kv_get "$dir/state/mode" mode
    fzx::_kv_get "$dir/meta/parent" parent
    fzx::_kv_get "$dir/meta/owner_pid" owner
    fzx::_kv_get "$dir/meta/cwd" cwd
    status=dead
    fzx::owner_alive "${dir%/}" && status=alive
    printf '%-28s %-16s %-28s %-8s %-6s %s\n' "$sid" "$module${mode:+:$mode}" "${parent:--}" "$owner" "$status" "$cwd"
  done
}

fzx::_debug_tail() {
  local sid="${1:-}"
  [[ -f "$FZX_LOG_FILE" ]] || : > "$FZX_LOG_FILE"
  if [[ -n "$sid" ]]; then
    # one that is gone still has its lines
    [[ -d "$FZX_SESSIONS_DIR/$sid" ]] || grep -q -m1 -F -- " $sid " "$FZX_LOG_FILE" || fzx::die 2 "debug: no such session: $sid"
    tail -n 50 -F -- "$FZX_LOG_FILE" | grep --line-buffered -F " $sid "
  else
    tail -n 50 -F -- "$FZX_LOG_FILE"
  fi
}

# fzx::_debug_row <key> <value>: one row of the debug preview, the value cut to $width (the caller's)
fzx::_debug_row() {
  local _v="${2%$'\n'}" _c=""
  _v="${_v//$'\n'/ }"
  ((${#_v} > width)) && _v="${_v:0:width-1}…"
  if [[ -z "${_dbg_key-}" ]]; then
    printf '  %-22s %s\n' "$1" "$_v"
    return
  fi
  # the value's color by what it looks like: a failure, a live one, a number, a path, else plain
  shopt -s nocasematch
  case "$_v" in
    *"(dead)"* | error* | *": error"* | *"error:"* | *"not found"* | *"no such"*) _c="$_dbg_bad" ;;
    *"(alive)"*) _c="$_dbg_ok" ;;
    /* | \~/*) _c="$_dbg_path" ;;
    *)
      if [[ "$_v" =~ ^-?[0-9]+(\.[0-9]+)?(s|ms)?$ || "$_v" =~ ^[0-9]+\ lines, ]]; then
        _c="$_dbg_num"
      else
        _c="$_dbg_val"
      fi
      ;;
  esac
  shopt -u nocasematch
  printf '  %s%-22s%s %s%s%s\n' "$_dbg_key" "$1" "$_dbg_r" "$_c" "$_v" "$_dbg_r"
}

# fzx::_debug_params: a row per FZX_* parameter; arrays one row per element, NAME[KEY]
fzx::_debug_params() {
  local _n _k _attrs
  while IFS= read -r _n; do
    _attrs="$(declare -p "$_n" 2> /dev/null)"
    case "$_attrs" in
      "declare -A"* | "declare -a"*)
        local -n _ref="$_n"
        while IFS= read -r _k; do
          [[ -n "$_k" ]] && fzx::_debug_row "${_n}[$_k]" "${_ref[$_k]}"
        done < <(printf '%s\n' "${!_ref[@]}" | LC_ALL=C sort -V)
        unset -n _ref
        ;;
      *) fzx::_debug_row "$_n" "${!_n}" ;;
    esac
  done < <(compgen -v FZX_ | LC_ALL=C sort)
}

# fzx::debug_preview [focused line]: the debug key's preview (f2) for the attached session. Runs as a
# preview command, so FZF_* holds fzf's live state (query, position, counts, preview size).
fzx::debug_preview() {
  local line="${1:-}" width=$((${FZF_PREVIEW_COLUMNS:-120} - 26)) dir="$FZX_SESSION_DIR" f key val label owner status
  ((width > 20)) || width=20
  # section headings, row names, and values by kind (FZX_COLORS[debug_*]); NO_COLOR: plain text, the same layout
  local b="" d="" r="" _dbg_key="" _dbg_val="" _dbg_num="" _dbg_path="" _dbg_ok="" _dbg_bad="" _dbg_r=""
  if [[ -z "${NO_COLOR:+x}" ]]; then
    fzx::require config
    fzx::config_colors "$FZX_MODULE_DIR" "$FZX_MODULE"
    b=$'\e['"${FZX_COLORS[debug_heading]:-1;38;5;75}m" d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m'
    _dbg_key=$'\e['"${FZX_COLORS[debug_key]:-38;5;110}m" _dbg_val=$'\e['"${FZX_COLORS[debug_value]:-38;5;252}m"
    _dbg_num=$'\e['"${FZX_COLORS[debug_number]:-38;5;179}m" _dbg_path=$'\e['"${FZX_COLORS[debug_path]:-38;5;114}m"
    _dbg_ok=$'\e['"${FZX_COLORS[debug_ok]:-38;5;114}m" _dbg_bad=$'\e['"${FZX_COLORS[debug_bad]:-38;5;203}m" _dbg_r="$r"
  fi

  fzx::session_label label
  printf '%ssession%s %s\n' "$b" "$r" "$FZX_SESSION"
  fzx::_debug_row path "$label"
  fzx::_kv_get "$dir/meta/owner_pid" owner || owner=""
  status=dead
  fzx::owner_alive "$dir" && status=alive
  fzx::_debug_row owner "${owner:--} ($status)"

  printf '\n%smeta/%s\n' "$b" "$r"
  for f in "$dir"/meta/*; do
    [[ -f "$f" ]] || continue
    key="${f##*/}"
    val=""
    case "$key" in
      # NUL-separated lists: _kv_get would stop at the first NUL
      args | modes)
        local -a _list=()
        mapfile -d '' -t _list < "$f"
        ((${#_list[@]})) && printf -v val '%q ' "${_list[@]}"
        val="${val% }"
        ;;
      *) fzx::_kv_get "$f" val || : ;;
    esac
    fzx::_debug_row "$key" "$val"
  done

  printf '\n%sstate/%s\n' "$b" "$r"
  for f in "$dir"/state/*; do
    [[ -f "$f" ]] || continue
    val=""
    fzx::_kv_get "$f" val || :
    fzx::_debug_row "${f##*/}" "$val"
  done

  printf '\n%sdata/%s %s(cached source output per mode)%s\n' "$b" "$r" "$d" "$r"
  for f in "$dir"/data/*; do
    [[ -f "$f" ]] || continue
    fzx::_debug_row "${f##*/}" "$(wc -l < "$f" | tr -d ' ') lines, $((EPOCHSECONDS - $(stat -c %Y -- "$f")))s old"
  done

  local persist="" cache_key="" mode=""
  fzx::_kv_get "$dir/meta/persist" persist || :
  if [[ "$persist" == cache:* ]] && fzx::_kv_get "$dir/meta/cache_key" cache_key; then
    printf '\n%spersistent cache%s %s\n' "$b" "$r" "$persist"
    for f in "$FZX_CACHE_DIR/$FZX_MODULE/$cache_key"/*; do
      [[ -f "$f" ]] || continue
      fzx::_debug_row "${f##*/}" "$((EPOCHSECONDS - $(stat -c %Y -- "$f")))s old  $f"
    done
  fi

  # the module's own section: <module>::debug from its preview.sh, when it has one
  # (looked for first: importing a missing function logs an error)
  if grep -qs "^$FZX_MODULE::debug()" "$FZX_MODULE_DIR/preview.sh" && fzx::_cb_import preview debug 2> /dev/null; then
    printf '\n%s%s%s %s(%s::debug)%s\n' "$b" "$FZX_MODULE" "$r" "$d" "$FZX_MODULE" "$r"
    # a line that reports a failure or a warning in debug_bad
    "$FZX_MODULE::debug" 2>&1 | awk -v bad="$_dbg_bad" -v r="$_dbg_r" '
      bad != "" && tolower($0) ~ /(^|[^a-z])(error|warning|failed)([^a-z]|$)|not found|no such/ { print "  " bad $0 r; next }
      { print "  " $0 }'
  fi

  printf '\n%sfzf%s %s(as exported to this preview)%s\n' "$b" "$r" "$d" "$r"
  while IFS='=' read -r key val; do
    fzx::_debug_row "$key" "$val"
  done < <(env | grep -E '^FZF_[A-Z_]+=' | sort)

  # every FZX_* parameter, the module's config layers loaded (as its source and actions see them)
  if [[ -z "${_FZX_CB_CONFIG:-}" ]]; then
    fzx::require config
    fzx::config_load "$FZX_MODULE_DIR" "$FZX_MODULE" 2> /dev/null && _FZX_CB_CONFIG=1
  fi
  printf '\n%sfzx%s %s(FZX_* with the module'"'"'s config loaded)%s\n' "$b" "$r" "$d" "$r"
  fzx::_debug_params

  if [[ -n "$line" ]]; then
    printf '\n%sfocused line%s %s(tabs shown as ⇥)%s\n' "$b" "$r" "$d" "$r"
    printf '  %s\n' "${line//$'\t'/$d⇥$r}"
  fi
}
