#!/usr/bin/env bash
# gc: remove session trees whose owner died (crash, killed terminal), orphaned children, and stale
# persistent cache entries. Runs quietly on every new session and as `fzx gc`.

# fzx::gc [--all] [--quiet]   --all also removes trees kept with --keep
fzx::gc() {
  local all=0 quiet=0 dir sid root keep trees=0 orphans=0 files=0
  while (($#)); do
    case "$1" in
      --all) all=1 ;;
      --quiet) quiet=1 ;;
      *)
        printf 'fzx: gc: unknown switch or word: %s\n' "$1" >&2
        fzx::require help
        fzx::help_page "fzx gc" >&2
        return 2
        ;;
    esac
    shift
  done
  fzx::require config
  fzx::config_load

  for dir in "$FZX_SESSIONS_DIR"/*/; do
    dir="${dir%/}"
    [[ -d "$dir/meta" ]] || continue
    sid="${dir##*/}"
    root="$sid"
    fzx::_kv_get "$dir/meta/root" root || :
    if [[ "$root" == "$sid" ]]; then
      fzx::owner_alive "$dir" && continue
      fzx::_gc_being_made "$dir" && continue
      keep=""
      fzx::_kv_get "$dir/meta/keep" keep || :
      [[ "$keep" == 1 ]] && ((!all)) && continue
      # destroy in a subshell: attaching changes FZX_SESSION, which the caller may still need
      (fzx::session_attach "$sid" && fzx::session_destroy) && trees=$((trees + 1))
    elif [[ ! -d "$FZX_SESSIONS_DIR/$root/meta" ]]; then
      rm -rf -- "$dir"
      orphans=$((orphans + 1))
    fi
  done

  # what a killed source left (fzx::mktemp), and stdin spools whose fzx died before a session took them
  local tmp pid
  for tmp in "$FZX_CACHE_DIR"/tmp/* "$FZX_RUNTIME_DIR"/stdin.*; do
    pid="${tmp##*/}" pid="${pid#stdin.}" pid="${pid%%.*}"
    [[ "$pid" =~ ^[0-9]+$ && ! -d "/proc/$pid" ]] && rm -rf -- "$tmp"
  done

  # a shell dump cut off half way (modules/shell/dump.zsh: FILE.PID)
  for tmp in "$FZX_STATE_DIR"/shell/{dump.tsv,functions.zsh,zstyles.tsv}.* "$FZX_STATE_DIR"/keybindings/zsh.tsv.*; do
    pid="${tmp##*.}"
    [[ "$pid" =~ ^[0-9]+$ && ! -d "/proc/$pid" ]] && rm -f -- "$tmp"
  done

  if [[ -d "$FZX_CACHE_DIR" ]]; then
    # in minutes: -mtime takes no "0 days or more". Not the locks (fzx::lock), which are never written: one deleted while
    # held no longer keeps a second scan out; nor tmp/, which the loop above sees to
    local age=$((FZX_CACHE_MAX_AGE_DAYS * 1440 - 1))
    ((age < 0)) && age=0
    files="$(find "$FZX_CACHE_DIR" -type f ! -name "*.lock" ! -path "$FZX_CACHE_DIR/tmp/*" -mmin "+$age" -print -delete 2> /dev/null | wc -l)"
    find "$FZX_CACHE_DIR" -mindepth 1 -type d -empty -delete 2> /dev/null
  fi

  fzx::require stats
  fzx::stats_prune
  fzx::require bench
  fzx::bench_prune
  fzx::_gc_log_rotate

  ((trees + orphans + files)) && fzx::log info "gc: removed $trees trees, $orphans orphans, $files cache files"
  ((quiet)) || printf 'removed %s session trees, %s orphaned sessions, %s cache files\n' "$trees" "$orphans" "$files"
  return 0
}

# fzx::_gc_being_made <session dir>: another fzx may still be writing its keys: no owner recorded yet, and its id
# (which starts with the epoch) is under 30 seconds old. One left so by a crash goes to a later gc
fzx::_gc_being_made() {
  local _owner="" _made="${1##*/}" _age
  fzx::_kv_get "$1/meta/owner_pid" _owner || :
  _made="${_made%%-*}"
  [[ -z "$_owner" && "$_made" =~ ^[0-9]+$ ]] || return 1
  _age=$((EPOCHSECONDS - 10#$_made))
  ((_age >= 0 && _age < 30))
}

# fzx::_gc_log_rotate: past FZX_LOG_MAX_KB, its last FZX_LOG_MAX_KB become fzx.log.1 and the log is emptied. In
# place, not renamed: a source or action still running has it open as its stderr, and would go on filling the
# renamed file where nothing looks at its size (one reached 38 GB). They append, so they carry on at its start
fzx::_gc_log_rotate() {
  local size max=$((${FZX_LOG_MAX_KB:-1024} * 1024)) tmp="$FZX_LOG_FILE.1.$BASHPID"
  [[ -f "$FZX_LOG_FILE" ]] || return 0
  size="$(stat -c %s -- "$FZX_LOG_FILE" 2> /dev/null)" || return 0
  ((size > max)) || return 0
  tail -c "$max" -- "$FZX_LOG_FILE" > "$tmp" 2> /dev/null &&
    mv -f -- "$tmp" "$FZX_LOG_FILE.1"
  rm -f -- "$tmp"
  # even when nothing could be kept (a full disk)
  : > "$FZX_LOG_FILE"
  fzx::log info "log rotated at $((size / 1024))K (previous: ${FZX_LOG_FILE##*/}.1)"
}

# fzx::log_guard_start / fzx::log_guard_stop: while this fzx runs, rotate the log whenever it is too large, every
# FZX_LOG_CHECK seconds (0: only at launch): whatever writes to it in between does not have to stop for that
fzx::log_guard_start() {
  _FZX_LOG_GUARD=""
  [[ "${FZX_LOG_CHECK:-15}" =~ ^[1-9][0-9]*$ ]] || return 0
  (
    trap '[[ -n "${nap:-}" ]] && kill "$nap" 2> /dev/null; exit 0' TERM
    # $$ is the fzx that started this: gone without stopping it (kill -9), it ends too
    while kill -0 "$$" 2> /dev/null; do
      sleep "${FZX_LOG_CHECK:-15}" &
      nap=$!
      wait "$nap"
      fzx::_gc_log_rotate
    done
  ) < /dev/null > /dev/null 2>&1 3>&- &
  _FZX_LOG_GUARD=$!
  disown
}

fzx::log_guard_stop() {
  [[ -n "${_FZX_LOG_GUARD:-}" ]] && kill "$_FZX_LOG_GUARD" 2> /dev/null
  _FZX_LOG_GUARD=""
  return 0
}
