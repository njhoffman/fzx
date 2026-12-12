#!/usr/bin/env bash
# session: create, attach to and destroy session directories; read and write meta/state keys.
# Sessions form a tree: navigating to another module creates a child linked to its parent; all
# sessions in a tree share the root's id in meta/root and are destroyed together by the owner.

FZX_SESSIONS_DIR="$FZX_RUNTIME_DIR/sessions"

# fzx::session_create <module> <module_dir> [args...]; creates a root session owned by this process.
# Sets and exports FZX_SESSION, FZX_SESSION_DIR.
fzx::session_create() {
  local start
  fzx::_session_new "$@" || return 1
  fzx::pid_start $$ start
  fzx::meta_set root "$FZX_SESSION"
  fzx::meta_set owner_pid "$$"
  fzx::meta_set owner_start "$start"
  fzx::log_args "${@:3}"
  fzx::log info "session created module=$1 args=$FZX_LOGGED cwd=$PWD"
}

# fzx::session_create_child <module> <module_dir> [args...]; child of the attached session.
# Sets and exports FZX_SESSION, FZX_SESSION_DIR to the child.
fzx::session_create_child() {
  local parent="$FZX_SESSION" root owner owner_start
  fzx::meta_get root root || root="$parent"
  fzx::meta_get owner_pid owner || owner=""
  fzx::meta_get owner_start owner_start || owner_start=""
  fzx::_session_new "$@" || return 1
  fzx::meta_set parent "$parent"
  fzx::meta_set root "$root"
  fzx::meta_set owner_pid "$owner"
  fzx::meta_set owner_start "$owner_start"
  # what a private screen opens shows its rows too
  [[ "${_FZX_PRIVATE:-0}" == 1 ]] && fzx::meta_set private 1
  fzx::log_args "${@:3}"
  fzx::log info "session created module=$1 args=$FZX_LOGGED parent=$parent"
}

fzx::_session_new() {
  local module="$1" module_dir="$2" now key
  shift 2
  fzx::now_ms now
  FZX_SESSION="${EPOCHSECONDS}-$BASHPID-$RANDOM"
  FZX_SESSION_DIR="$FZX_SESSIONS_DIR/$FZX_SESSION"
  export FZX_SESSION FZX_SESSION_DIR

  mkdir -p "$FZX_SESSION_DIR"/{meta,state,data,children} || return 1
  # until fzf starts (fzx::_launch)
  _FZX_SESSION_NEW=1
  fzx::meta_set module "$module"
  fzx::meta_set module_dir "$module_dir"
  fzx::meta_set cwd "$PWD"
  fzx::meta_set started_ms "$now"
  if (($#)); then
    printf '%s\0' "$@" > "$FZX_SESSION_DIR/meta/args"
  else
    : > "$FZX_SESSION_DIR/meta/args"
  fi
  # identifies "the same view" across sessions for the persistent cache: module, args and cwd
  key="$(printf '%s\0' "$module" "$PWD" "$@" | md5sum)"
  fzx::meta_set cache_key "${key%% *}"
}

# fzx::pid_start <pid> <var>: process start time (clock ticks since boot), empty if the pid is gone.
# Stored with owner_pid so a recycled pid is not mistaken for a live owner.
fzx::pid_start() {
  local _stat _fields
  printf -v "$2" '%s' ""
  [[ -r "/proc/$1/stat" ]] || return 1
  IFS= read -r _stat < "/proc/$1/stat" 2> /dev/null || return 1
  # the command name (field 2) may contain spaces and parens: split after the last ')'
  read -r -a _fields <<< "${_stat##*) }"
  printf -v "$2" '%s' "${_fields[19]}"
}

# fzx::owner_alive <session dir>: the owner process recorded in the session still runs
fzx::owner_alive() {
  local _pid="" _start="" _now
  fzx::_kv_get "$1/meta/owner_pid" _pid || return 1
  fzx::_kv_get "$1/meta/owner_start" _start || :
  [[ -n "$_pid" ]] && fzx::pid_start "$_pid" _now || return 1
  [[ -z "$_start" || "$_now" == "$_start" ]]
}

# fzx::session_attach [sid]; defaults to $FZX_SESSION
fzx::session_attach() {
  local sid="${1:-${FZX_SESSION:-}}"
  [[ -n "$sid" && "$sid" != */* && -d "$FZX_SESSIONS_DIR/$sid/meta" ]] || return 1
  FZX_SESSION="$sid"
  FZX_SESSION_DIR="$FZX_SESSIONS_DIR/$sid"
  export FZX_SESSION FZX_SESSION_DIR
  # its rows stay out of the log (fzx::log_args)
  _FZX_PRIVATE=0
  [[ -f "$FZX_SESSION_DIR/meta/private" ]] && _FZX_PRIVATE=1
  return 0
}

# destroy the attached session and every session whose root it is
fzx::session_destroy() {
  [[ -n "${FZX_SESSION:-}" && "$FZX_SESSION_DIR" == "$FZX_SESSIONS_DIR/$FZX_SESSION" ]] || return 1
  [[ -d "$FZX_SESSION_DIR" ]] || return 0
  local dir root n=0
  for dir in "$FZX_SESSIONS_DIR"/*/; do
    dir="${dir%/}"
    [[ "$dir" == "$FZX_SESSION_DIR" ]] && continue
    root=""
    fzx::_kv_get "$dir/meta/root" root
    if [[ "$root" == "$FZX_SESSION" ]]; then
      fzx::bg_stop "$dir"
      rm -rf -- "$dir"
      n=$((n + 1))
    fi
  done
  fzx::bg_stop "$FZX_SESSION_DIR"
  rm -rf -- "$FZX_SESSION_DIR"
  fzx::log info "session destroyed (and $n children)"
}

# fzx::bg_stop [session dir]: end the background job a session's screen started (state/bg_pgid: a process
# group of its own, the menu's summary refresh), so it stops competing with the screen that follows. Only a
# group still led by a process of that session (FZX_SESSION in its environment) is signalled: a pid used
# again since is left alone. Needs /proc; without it the job runs to its end as before.
fzx::bg_stop() {
  local _d="${1:-$FZX_SESSION_DIR}" _g=""
  _d="${_d%/}"
  # in a condition, so a caller under errexit carries on when there is nothing to stop
  local _alive=0
  fzx::bg_alive "$_d" _g || _alive=1
  rm -f -- "$_d/state/bg_pgid"
  ((_alive == 0)) || return 0
  kill -TERM -- "-$_g" 2> /dev/null
  declare -F fzx::log > /dev/null && fzx::log info "background job $_g of ${_d##*/} stopped"
  return 0
}

# fzx::bg_alive [session dir] [var]: succeeds while the session's recorded background job (state/bg_pgid) is
# still led by a process of that session (FZX_SESSION in its environment), its group id into var. Fails
# with no record, a dead leader, a pid used again by another session, or no /proc
fzx::bg_alive() {
  # locals named apart from any caller's variable (bg_stop passes _g): printf -v would set the local instead
  local _bga_dir="${1:-$FZX_SESSION_DIR}" _bga_pg="" _bga_sid
  _bga_dir="${_bga_dir%/}"
  fzx::_kv_get "$_bga_dir/state/bg_pgid" _bga_pg 2> /dev/null || return 1
  [[ "$_bga_pg" =~ ^[0-9]+$ && -r "/proc/$_bga_pg/environ" ]] || return 1
  _bga_sid="${_bga_dir##*/}"
  # grep reads the file itself: piped from tr, its early exit on a match could kill tr (SIGPIPE, a large
  # environment written in more than one go) and pipefail fail the check, leaving the job running
  grep -qxzF "FZX_SESSION=$_bga_sid" "/proc/$_bga_pg/environ" 2> /dev/null || return 1
  [[ -z "${2:-}" ]] || printf -v "$2" '%s' "$_bga_pg"
}

# fzx::session_goto_args <args...>: the args `nav goto --ancestor` matches this session by, when its own differ
# in form (files: none, or a relative or symlinked directory, where goto passes the resolved one)
fzx::session_goto_args() {
  printf '%s\0' "$@" > "$FZX_SESSION_DIR/meta/goto_args"
}

# module arguments stored at creation, into the FZX_ARGS array
# shellcheck disable=SC2034  # FZX_ARGS is the output, read by callers
fzx::session_args() {
  FZX_ARGS=()
  [[ -s "$FZX_SESSION_DIR/meta/args" ]] && mapfile -d '' -t FZX_ARGS < "$FZX_SESSION_DIR/meta/args"
  return 0
}

# modes recorded at launch, into the FZX_MODES array; a module without modes has the single mode "main"
fzx::session_modes() {
  FZX_MODES=()
  [[ -s "$FZX_SESSION_DIR/meta/modes" ]] && mapfile -d '' -t FZX_MODES < "$FZX_SESSION_DIR/meta/modes"
  ((${#FZX_MODES[@]})) || FZX_MODES=(main)
}

# fzx::session_mode <var>: current mode (state/mode, else the first mode); expects FZX_MODES loaded
fzx::session_mode() {
  fzx::state_get mode "$1" && [[ -n "${!1}" ]] || printf -v "$1" '%s' "${FZX_MODES[0]}"
}

# fzx::session_label <var>: "module:mode" of every session from the root down to this one (a mode with a title
# of its own by that: meta/mode_title.<mode>, lib/opts.sh)
# (locals are _-prefixed so they cannot shadow the caller's variable)
fzx::session_label() {
  local _dir="$FZX_SESSION_DIR" _sid _module _mode _label="" _depth=0
  while [[ -d "$_dir/meta" ]] && ((_depth++ < 32)); do
    _module="" _mode=""
    fzx::_kv_get "$_dir/meta/module" _module || :
    fzx::_kv_get "$_dir/state/mode" _mode || :
    [[ -n "$_mode" ]] && { fzx::_kv_get "$_dir/meta/mode_title.$_mode" _mode || :; }
    _label="$_module${_mode:+:$_mode}${_label:+ > $_label}"
    _sid=""
    fzx::_kv_get "$_dir/meta/parent" _sid || break
    _dir="$FZX_SESSIONS_DIR/$_sid"
  done
  printf -v "$1" '%s' "$_label"
}

# fzx::persist_ttl <policy> <var>: validate a persist policy; var gets the ttl in seconds (0 unless cache:)
fzx::persist_ttl() {
  printf -v "$2" '%s' 0
  case "$1" in
    none | session) return 0 ;;
    cache:*) fzx::parse_duration "${1#cache:}" "$2" ;;
    *) return 1 ;;
  esac
}

# fzx::_kv_get <file> <var>: whole file content into var; returns 1 when the file is missing
fzx::_kv_get() {
  [[ -f "$1" ]] || return 1
  IFS= read -r -d '' "$2" < "$1" || :
}

# (a session being created, _FZX_SESSION_NEW, has no reader yet: a new key is written in place, without mv's fork)
fzx::_kv_set() {
  if [[ -n "${_FZX_SESSION_NEW:-}" && ! -e "$1" ]]; then
    printf '%s' "$2" > "$1"
    return
  fi
  local tmp="$1.$BASHPID"
  printf '%s' "$2" > "$tmp" && mv -f -- "$tmp" "$1"
}

# fzx::meta_get <key> <var> / fzx::meta_set <key> <value>
fzx::meta_get() { fzx::_kv_get "$FZX_SESSION_DIR/meta/$1" "$2"; }
fzx::meta_set() { fzx::_kv_set "$FZX_SESSION_DIR/meta/$1" "$2"; }

# fzx::state_get <key> <var> / fzx::state_set <key> <value>
fzx::state_get() { fzx::_kv_get "$FZX_SESSION_DIR/state/$1" "$2"; }
fzx::state_set() { fzx::_kv_set "$FZX_SESSION_DIR/state/$1" "$2"; }

# fzx::data_path <var> <view>: path of the cached source output for a view (fzx::data_key)
fzx::data_path() { printf -v "$1" '%s/data/%s' "$FZX_SESSION_DIR" "$2"; }
