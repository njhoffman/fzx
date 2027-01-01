#!/usr/bin/env bash
# core: paths, lazy library loading and small helpers. Safe to source more than once.

[[ -n "${_FZX_CORE_LOADED:-}" ]] && return 0
_FZX_CORE_LOADED=1

FZX_ROOT="${FZX_ROOT:-$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)}"
# shellcheck disable=SC2034  # used by opts.sh and nav.sh to build callback commands
FZX_BIN="$FZX_ROOT/bin/fzx"
FZX_RUNTIME_DIR="${FZX_RUNTIME_DIR:-${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}/fzx-$UID}/fzx}"
# without XDG_RUNTIME_DIR it is under /tmp, where another user could have made it first, with sessions naming scripts of
# theirs to source: only one that is ours, and closed to others
# (one already there and ours is taken as it is, with no process started: every callback loads this, and fzx made
# it closed; only a missing, foreign or linked one runs mkdir and chmod)
if [[ "$FZX_RUNTIME_DIR" == "${TMPDIR:-/tmp}/fzx-$UID/fzx" ]] &&
  [[ ! -d "${FZX_RUNTIME_DIR%/*}" || -L "${FZX_RUNTIME_DIR%/*}" || ! -O "${FZX_RUNTIME_DIR%/*}" ]]; then
  mkdir -m 700 -- "${FZX_RUNTIME_DIR%/*}" 2> /dev/null
  if [[ ! -d "${FZX_RUNTIME_DIR%/*}" || -L "${FZX_RUNTIME_DIR%/*}" || ! -O "${FZX_RUNTIME_DIR%/*}" ]] ||
    ! chmod 700 -- "${FZX_RUNTIME_DIR%/*}"; then
    printf 'fzx: %s is not a directory of yours: set FZX_RUNTIME_DIR\n' "${FZX_RUNTIME_DIR%/*}" >&2
    exit 1
  fi
fi
FZX_STATE_DIR="${FZX_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/fzx}"
FZX_CONFIG_DIR="${FZX_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/fzx}"
FZX_CACHE_DIR="${FZX_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/fzx}"
FZX_MODULE_PATH="${FZX_MODULE_PATH:-$FZX_CONFIG_DIR/modules:$FZX_ROOT/modules}"
export FZX_ROOT FZX_RUNTIME_DIR FZX_STATE_DIR FZX_CONFIG_DIR FZX_CACHE_DIR FZX_MODULE_PATH

declare -gA _FZX_LOADED=()
# the colors by name, set by the config layers: declared here so `${FZX_COLORS[dim]:-...}` reads a name even where no
# config was loaded (an indexed array would take "dim" as arithmetic, and a local named dim breaks it)
# shellcheck disable=SC2034  # the palette: read by lib/config.sh
declare -gA FZX_COLORS FZX_PALETTE FZX_PALETTE_BASE _FZX_PALETTE_THEME 2> /dev/null || :

# source libraries from lib/ once each: fzx::require log session
fzx::require() {
  local lib
  for lib in "$@"; do
    [[ -n "${_FZX_LOADED[$lib]:-}" ]] && continue
    # shellcheck source=/dev/null
    source "$FZX_ROOT/lib/$lib.sh" || return 1
    _FZX_LOADED[$lib]=1
  done
}

# fzx::tty_read <read options...>: read, with its prompt and readline's echo on the terminal. Both go to stderr, which
# fzx sends to the log for an action, so a read that prompts by itself shows nothing and logs what is typed. Real
# errors stay on stderr. Without a terminal it is a plain read, from whatever stdin the caller gave it
# shellcheck disable=SC2162  # the callers pass -r
fzx::tty_read() {
  if { : > /dev/tty; } 2> /dev/null; then
    read "$@" 2> /dev/tty
  else
    read "$@"
  fi
}

# fzx::split_keys <keys> <array var>: a comma list of keys into the array; a comma right after a
# modifier's dash, or alone, is the comma key itself (alt-, and alt-.,ctrl-x are two keys each)
fzx::split_keys() {
  local _s="$1" _tok="" _c _i _out=()
  # fast paths: one key; a list with no comma key in it (none leads, ends a modifier or doubles)
  if [[ "$_s" != *,* ]]; then
    eval "$2=(\"\$_s\")"
    return
  fi
  if [[ "$_s" != ,* && "$_s" != *,, && "$_s" != *,,* && "$_s" != *-,* ]]; then
    IFS=, read -r -a _out <<< "$_s"
    eval "$2=(\"\${_out[@]}\")"
    return
  fi
  for ((_i = 0; _i < ${#_s}; _i++)); do
    _c="${_s:_i:1}"
    if [[ "$_c" == , && -n "$_tok" && "$_tok" != *- ]]; then
      _out+=("$_tok")
      _tok=""
    else
      _tok+="$_c"
    fi
  done
  [[ -n "$_tok" ]] && _out+=("$_tok")
  eval "$2=(\"\${_out[@]}\")"
}

# fzx::mktemp <var> [mktemp options...]: a temporary file (-d: directory) for a source or preview, which fzf may kill
# before it can remove it: under FZX_CACHE_DIR/tmp, where gc removes those whose process is gone
fzx::mktemp() {
  local __mk_var="$1" __mk_path __mk_dir="$FZX_CACHE_DIR/tmp" __mk_pid="$BASHPID"
  shift
  [[ -d "$__mk_dir" ]] || mkdir -p -- "$__mk_dir" 2> /dev/null || __mk_dir="${TMPDIR:-/tmp}"
  __mk_path="$(mktemp "$@" "$__mk_dir/$__mk_pid.XXXXXX" 2> /dev/null)" || return
  printf -v "$__mk_var" '%s' "$__mk_path"
}

# fzx::tilde <path> [var]: a path as it is shown, ~ for the home directory: itself and what is in it, not a directory
# whose name only starts like it (/home/me2). Printed, or into the variable (no fork)
fzx::tilde() {
  local _ti_p="$1"
  if [[ -n "$HOME" && "$_ti_p" == "$HOME" ]]; then
    _ti_p="~"
  elif [[ -n "$HOME" && "$_ti_p" == "$HOME"/* ]]; then
    _ti_p="~${_ti_p:${#HOME}}"
  fi
  if (($# > 1)); then printf -v "$2" '%s' "$_ti_p"; else printf '%s\n' "$_ti_p"; fi
}

# fzx::version <var>: fzx's version, from the VERSION file ("unknown" without one)
fzx::version() {
  local _v="unknown"
  [[ -r "$FZX_ROOT/VERSION" ]] && read -r _v < "$FZX_ROOT/VERSION"
  printf -v "$1" '%s' "${_v:-unknown}"
}

# fzx::version_age <version> <var>: how long ago that version came out, "4 days ago": its tag's date (vX.Y.Z,
# in FZX_ROOT's git repository), else the date of its CHANGELOG.md section (by the day: "today"); empty when
# neither is known
fzx::version_age() {
  local _va_v="$1" _va_t="" _va_day="" _va_d _va_n _va_u
  if [[ -d "$FZX_ROOT/.git" || -f "$FZX_ROOT/.git" ]] && command -v git > /dev/null; then
    _va_t="$(git -C "$FZX_ROOT" for-each-ref --format='%(creatordate:unix)' "refs/tags/v$_va_v" 2> /dev/null)"
  fi
  if [[ ! "$_va_t" =~ ^[0-9]+$ ]]; then
    _va_t=""
    [[ -r "$FZX_ROOT/CHANGELOG.md" ]] &&
      _va_day="$(sed -n "s/^## \[${_va_v//./\\.}\] - \([0-9-]*\).*/\1/p" "$FZX_ROOT/CHANGELOG.md" | head -n 1)"
    [[ "$_va_day" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || { printf -v "$2" ''; return 0; }
    # whole days between the calendar dates
    _va_d=$((($(date -d "$(date +%F)" +%s) - $(date -d "$_va_day" +%s) + 43200) / 86400))
    if ((_va_d <= 0)); then printf -v "$2" 'today'; elif ((_va_d == 1)); then printf -v "$2" 'yesterday'; else
      fzx::_age_words "$((_va_d * 86400))" "$2"
    fi
    return 0
  fi
  fzx::_age_words "$((EPOCHSECONDS - _va_t))" "$2"
}

# fzx::_age_words <seconds> <var>: "just now", "5 minutes ago", "3 hours ago", "4 days ago", "2 months ago", "1 year ago"
fzx::_age_words() {
  local _aw_s="$1" _aw_n _aw_u
  ((_aw_s < 0)) && _aw_s=0
  if ((_aw_s < 60)); then printf -v "$2" 'just now'; return 0
  elif ((_aw_s < 3600)); then _aw_n=$((_aw_s / 60)) _aw_u=minute
  elif ((_aw_s < 86400)); then _aw_n=$((_aw_s / 3600)) _aw_u=hour
  elif ((_aw_s < 60 * 86400)); then _aw_n=$((_aw_s / 86400)) _aw_u=day
  elif ((_aw_s < 365 * 86400)); then _aw_n=$((_aw_s / (30 * 86400))) _aw_u=month
  else _aw_n=$((_aw_s / (365 * 86400))) _aw_u=year
  fi
  printf -v "$2" '%s ago' "$(fzx::plural "$_aw_n" "$_aw_u")"
}

# milliseconds since epoch into the named variable (no subshell)
fzx::now_ms() {
  local _us="${EPOCHREALTIME//[.,]/}"
  printf -v "$1" '%s' "$((_us / 1000))"
}

# fzx::parse_duration <90|90s|5m|2h|1d> <var>: seconds into var; fails on anything else or zero
fzx::parse_duration() {
  [[ "$1" =~ ^([0-9]+)([smhd]?)$ ]] || return 1
  local _n="${BASH_REMATCH[1]}"
  case "${BASH_REMATCH[2]}" in
    m) _n=$((_n * 60)) ;;
    h) _n=$((_n * 3600)) ;;
    d) _n=$((_n * 86400)) ;;
  esac
  ((_n > 0)) || return 1
  printf -v "$2" '%s' "$_n"
}

# fzx::detach <command...>: run a function or command in the background, orphaned at once (its parent subshell
# exits), so it outlives whatever started it: fzx rows' timeout (fzx::kill_tree follows parents) and fzf's kill of
# a source. Its output goes nowhere; nothing waits for it
fzx::detach() {
  ("$@" < /dev/null > /dev/null 2>&1 &)
}

# fzx::file_fresh <file> <ttl>: the file exists and is younger than the duration
fzx::file_fresh() {
  local _ttl _mtime
  [[ -f "$1" ]] && fzx::parse_duration "$2" _ttl || return 1
  _mtime="$(stat -c %Y -- "$1" 2> /dev/null)" || return 1
  ((EPOCHSECONDS - _mtime < _ttl))
}

# fzx::plural <n> <word> [plural]: prints "n word", or "n plural" (default: word plus "s") unless n is 1; no
# newline, so it goes inside a summary's printf. Blanks (BSD wc -l pads its count) are dropped; empty is 0.
fzx::plural() {
  local n="${1//[[:space:]]/}"
  n="${n:-0}"
  if [[ "$n" == 1 ]]; then printf '%s %s' "$n" "$2"; else printf '%s %s' "$n" "${3:-${2}s}"; fi
}

# fzx::lock <file> <var>: take the lock FILE for a scan, without waiting: an flock on an fd kept open, its
# number put in VAR, so a scan fzf kills (SIGKILL, no trap runs) leaves no stale lock: the kernel drops it with
# the fd. Fails when another process holds it. The scan's own leftovers are the caller's to clear while it
# holds the lock. The scan's commands run with the fd closed (`cmd {var}>&-`): a child outside the killed process
# group (timeout makes its own) would otherwise keep the lock until it ends. (A directory at FILE is an older
# fzx's lock, removed.)
fzx::lock() {
  local _fd
  mkdir -p -- "${1%/*}"
  [[ -d "$1" ]] && rmdir -- "$1" 2> /dev/null
  exec {_fd}>> "$1" || return 1
  if ! flock -n "$_fd"; then
    exec {_fd}>&-
    return 1
  fi
  printf -v "$2" '%s' "$_fd"
}

# fzx::unlock <fd>: release a lock fzx::lock took
fzx::unlock() {
  local _fd="${1:-}"
  [[ "$_fd" =~ ^[0-9]+$ ]] && exec {_fd}>&-
  :
}

# fzx::lock_wait <file> [seconds]: true when a scan held the lock FILE and has released it (waits up to SECONDS,
# default 600); false at once when none holds it, or on the timeout
fzx::lock_wait() {
  local _fd _ok=1
  [[ -f "$1" ]] || return 1
  exec {_fd}>> "$1" || return 1
  if ! flock -n "$_fd"; then
    flock -w "${2:-600}" "$_fd" && _ok=0
  fi
  exec {_fd}>&-
  return "$_ok"
}

# the same for awk summaries: awk "$FZX_AWK_PLURAL"' ... { print plural(n, "file") }', plural(n, "entry", "entries")
# shellcheck disable=SC2034  # read by the manifests' awk programs
FZX_AWK_PLURAL='function plural(n, w, p) { n += 0; return n " " (n == 1 ? w : (p != "" ? p : w "s")) }'

# fzx::kill_tree <pid...>: end the processes and everything they started (a timeout's: killing the shell alone leaves
# its gh, docker or curl running)
fzx::kill_tree() {
  local pids=()
  mapfile -t pids < <(ps -eo pid=,ppid= | awk -v roots="$*" '
    BEGIN { n = split(roots, r, " "); for (i = 1; i <= n; i++) want[r[i]] = 1 }
    { up[$1] = $2 }
    END { for (p in up) { q = p; d = 0; while (q in up && !(q in want) && d++ < 100) q = up[q]; if (q in want) print p } }')
  ((${#pids[@]} == 0)) || kill "${pids[@]}" 2> /dev/null
  return 0
}

# fzx::pause [rc]: on a terminal, wait for a key so the action's output is read before fzf draws over it. No rc:
# "(press a key)" dim, always; an rc: only when it is not 0, "failed (exit RC), press a key" in red. Nothing off a
# terminal (in the background fzf has the keyboard: a question would hang both). Returns rc (0 without one), so
# `fzx::pause "$rc" && fzx::pause` waits once either way. The action callback pauses on a foreground action's
# failure by itself, unless the action paused already (FZX_SESSION_DIR/paused.$$)
# shellcheck disable=SC2120  # rc is optional: most callers pass none
fzx::pause() {
  local rc="${1:-0}"
  (($# && rc == 0)) && return 0
  [[ -t 1 ]] || return "$rc"
  if ((rc)); then
    printf '\n\e[31mfailed (exit %s)\e[0m, press a key ' "$rc"
  else
    printf '\n\e[2m(press a key)\e[0m'
  fi
  IFS= read -rsn1 2> /dev/null < /dev/tty || :
  [[ -n "${FZX_SESSION_DIR:-}" && -d "$FZX_SESSION_DIR" ]] && : > "$FZX_SESSION_DIR/paused.$$"
  return "$rc"
}

# fzx::follow <command...>: a command that runs until ctrl-c (strace, docker logs -f, journalctl -f), or a function
# running one: ctrl-c ends it, not fzx, and is no failure; its status otherwise, so that what it said when it
# failed is read before the list comes back (the action callback pauses on a failure)
fzx::follow() {
  local _rc=0 _int=0
  trap '_int=1' INT
  "$@" || _rc=$?
  trap - INT
  ((_int || _rc == 130)) && return 0
  return "$_rc"
}

# fzx::sed_lines <sed args...>: sed writing each line as it is done (a preview drawing as it comes, a log
# followed). stdbuf -oL, not sed -u: -u also reads a byte per syscall, 5 to 30 times slower on a long input
fzx::sed_lines() {
  if command -v stdbuf > /dev/null; then
    stdbuf -oL sed "$@"
  else
    command sed -u "$@"
  fi
}

# fzx::glyphs_plain [-z | FIELD...]: stdin without the codepoints that make fzf and the terminal (tmux, with
# variation-selector-always-wide on) disagree on a row's width, so a row holding them pushes or pulls the border:
# the emoji and text variation selectors (U+FE0F, U+FE0E: a heart then draws as text), skin tones (U+1F3FB-U+1F3FF),
# the zero-width joiner (U+200D: a family emoji draws as its members) and the keycap mark (U+20E3). Zero-width
# spaces, direction marks and plain wide emoji agree already and stay. With FIELD numbers only those tab-separated
# fields change (a display column, never an id; N-: field N to the last, for text that may hold tabs); -z takes
# NUL-separated records whole. FZX_GLYPHS_PLAIN=0 passes
# everything through (a terminal that draws them as fzf counts them). Byte patterns, so any locale and awk do. A
# reader that stops early (fzf leaving, head) is no error worth a word: with SIGPIPE ignored, as CI runners start
# jobs, sed and awk would say "Broken pipe" on stderr, which lands in the list.
fzx::glyphs_plain() {
  if [[ "${FZX_GLYPHS_PLAIN:-1}" == 0 ]]; then
    command cat
  elif [[ "${1:-}" == -z || $# -eq 0 ]]; then
    # lines as they come, for a source that takes its time; not sed -u, which reads a byte at a time (history: 8s)
    local _lines=()
    [[ -z "${1:-}" ]] && command -v stdbuf > /dev/null && _lines=(stdbuf -oL)
    LC_ALL=C "${_lines[@]}" sed ${1:+-z} -e 's/\xef\xb8[\x8e\x8f]//g; s/\xe2\x80\x8d//g; s/\xf0\x9f\x8f[\xbb-\xbf]//g; s/\xe2\x83\xa3//g' 2> /dev/null
  else
    local IFS=,
    LC_ALL=C awk -F'\t' -v OFS='\t' -v fields="$*" 'BEGIN { n = split(fields, f, ",") }
      { for (i = 1; i <= n; i++) {
          last = f[i] ~ /-$/ ? NF : f[i] + 0
          for (j = f[i] + 0; j <= last && j <= NF; j++)
            gsub(/\357\270[\216\217]|\342\200\215|\360\237\217[\273-\277]|\342\203\243/, "", $j)
        }
        print; fflush() }' 2> /dev/null
  fi
}

# fzx::store_keep <name> <command...>: the command's output, kept in the session too (owner-only, gone with it), for the
# previews of the rows made of it: fzx::stored. Its exit status; a run that fails keeps nothing new
fzx::store_keep() {
  local _sk_file="${FZX_SESSION_DIR:+$FZX_SESSION_DIR/data/store-$1}" _sk_rc=0
  local _sk_tmp="$_sk_file.$BASHPID"
  shift
  [[ -n "$_sk_file" && -d "${_sk_file%/*}" ]] || { "$@"; return; }
  (umask 077; "$@" > "$_sk_tmp") || _sk_rc=$?
  command cat -- "$_sk_tmp"
  if ((_sk_rc == 0)); then command mv -f -- "$_sk_tmp" "$_sk_file"; else command rm -f -- "$_sk_tmp"; fi
  return "$_sk_rc"
}

# fzx::stored <name> <command...>: what the session's list kept under that name, else the command's output
fzx::stored() {
  local _st_file="${FZX_SESSION_DIR:+$FZX_SESSION_DIR/data/store-$1}"
  if [[ -n "$_st_file" && -f "$_st_file" ]]; then command cat -- "$_st_file"; else "${@:2}"; fi
}

# fzx::tee <tee's arguments>: GNU's tee where it goes by another name (Ubuntu, whose tee is uutils'): that of uutils 0.10
# aborts, the list cut short with it, when the user's pipes are near the kernel's limit and new ones come small
fzx::tee() {
  if command -v gnutee > /dev/null; then command gnutee "$@"; else command tee "$@"; fi
}

# fzx::sgr_strip: stdin with its SGR escapes (colors, bold, underline) taken out, line by line as it comes. fzx
# honours NO_COLOR here, once, for every module's rows and previews (lib/callback.sh, lib/rows.sh), so a module
# that colors without asking (git --color=always) is plain too. Other escapes (images, hyperlinks) pass.
fzx::sgr_strip() {
  local _lines=()
  command -v stdbuf > /dev/null && _lines=(stdbuf -oL)
  LC_ALL=C "${_lines[@]}" sed -e 's/\x1b\[[0-9;:]*m//g' 2> /dev/null
}

# fzx::no_color: NO_COLOR is set and not empty (https://no-color.org)
fzx::no_color() { [[ -n "${NO_COLOR:-}" ]]; }
# fzx::plain_if_asked <command...>: run it, its output without colors under NO_COLOR; its exit status
fzx::plain_if_asked() {
  if fzx::no_color; then
    "$@" | fzx::sgr_strip
    return "${PIPESTATUS[0]}"
  fi
  "$@"
}
# fzx::age_short <seconds> <var>: an age in a few characters, newest-first lists' column: now, 5m, 3h, 12d, 4mo, 2y
fzx::age_short() {
  local _s="$1" _a
  if ((_s < 60)); then _a=now
  elif ((_s < 3600)); then _a="$((_s / 60))m"
  elif ((_s < 86400)); then _a="$((_s / 3600))h"
  elif ((_s < 86400 * 60)); then _a="$((_s / 86400))d"
  elif ((_s < 86400 * 730)); then _a="$((_s / 2592000))mo"
  else _a="$((_s / 31536000))y"; fi
  printf -v "$2" '%s' "$_a"
}
# the same for awk: prepend it to the program (awk "$FZX_AWK_AGE"'...'), age_short(seconds)
# shellcheck disable=SC2016,SC2034  # awk, not shell; read by the sources
FZX_AWK_AGE='
  function age_short(s) {
    return s < 60 ? "now" : s < 3600 ? int(s / 60) "m" : s < 86400 ? int(s / 3600) "h" : s < 86400 * 60 ? int(s / 86400) "d" :
      s < 86400 * 730 ? int(s / 2592000) "mo" : int(s / 31536000) "y"
  }
'
# the ways a list writes a date, for awk (needs FZX_AWK_AGE): date_text(style, seconds ago, YYYY-MM-DD), "2 days" for ago,
# "2d" for ago-min, the day for date, nothing for off. At most FZX_DATE_WIDTHS[style] columns, DATE and a sort's
# arrow included
# shellcheck disable=SC2034  # read by the sources
declare -gA FZX_DATE_WIDTHS=([off]=0 [ago-min]=5 [ago]=10 [date]=10)
# shellcheck disable=SC2016,SC2034  # awk, not shell; read by the sources
FZX_AWK_DATE='
  function _plural(n, unit) { return n " " unit (n == 1 ? "" : "s") }
  function date_text(style, s, day) {
    if (style == "off") return ""
    if (style == "date") return day
    if (style == "ago-min") return age_short(s)
    return s < 60 ? "now" : s < 3600 ? _plural(int(s / 60), "minute") : s < 86400 ? _plural(int(s / 3600), "hour") :
      s < 86400 * 60 ? _plural(int(s / 86400), "day") : s < 86400 * 365 ? _plural(int(s / 2592000), "month") : _plural(int(s / 31536000), "year")
  }
'
# fzx::date_style <var>: how the rows write their dates, from the module's dates toggle (FZX_TOGGLES): a style of
# FZX_DATE_WIDTHS, off when it is not on, ago when nothing set the toggles
fzx::date_style() {
  local _ds_t _ds=off
  [[ -n "${FZX_TOGGLES+set}" ]] || _ds=ago
  for _ds_t in ${FZX_TOGGLES:-}; do
    case "$_ds_t" in
      dates) _ds=ago ;;
      dates=*) _ds="${_ds_t#*=}" ;;
    esac
  done
  [[ -n "${FZX_DATE_WIDTHS[$_ds]:-}" ]] || _ds=ago
  printf -v "$1" '%s' "$_ds"
}
# for awk under a UTF-8 locale: cells(s), the columns s takes on screen (East Asian wide characters and emoji count
# two, combining marks and zero-width characters none); cell_pad(s, w), s padded to w columns, or cut to w with an
# ellipsis. Prepend it as FZX_AWK_AGE. The ranges as UTF-8 bytes: $'\u...' would depend on the locale bash parses in
_fzx_wide=$'\xe1\x84\x80'-$'\xe1\x85\x9f'$'\xe2\xba\x80'-$'\xe3\x80\xbe'$'\xe3\x81\x81'-$'\xea\x93\x8f'$'\xea\xb0\x80'-$'\xed\x9e\xa3'$'\xef\xa4\x80'-$'\xef\xab\xbf'$'\xef\xb8\xb0'-$'\xef\xb9\x8f'$'\xef\xbc\x80'-$'\xef\xbd\xa0'$'\xef\xbf\xa0'-$'\xef\xbf\xa6'$'\xf0\x9f\x8c\x80'-$'\xf0\x9f\x99\x8f'$'\xf0\x9f\xa4\x80'-$'\xf0\x9f\xa7\xbf'$'\xf0\x9f\xa9\xb0'-$'\xf0\x9f\xab\xbf'$'\xf0\xa0\x80\x80'-$'\xf0\xbf\xbf\xbd'
_fzx_zero=$'\xcc\x80'-$'\xcd\xaf'$'\xe2\x80\x8b'-$'\xe2\x80\x8f'$'\xe2\x83\x90'-$'\xe2\x83\xbf'$'\xef\xb8\x80'-$'\xef\xb8\x8f'
# shellcheck disable=SC2016,SC2034  # awk, not shell; read by the sources
FZX_AWK_CELLS='
  function cells(s,  t) {
    if (s !~ /[^\001-\177]/) return length(s)
    t = s; return length(s) + gsub(/['"$_fzx_wide"']/, "", t) - gsub(/['"$_fzx_zero"']/, "", t)
  }
  function cell_pad(s, w,  n, out, i, c, cw) {
    # ASCII (most titles and names): a column a character
    if (s !~ /[^\001-\177]/) {
      n = length(s)
      return n <= w ? s sprintf("%" (w - n) "s", "") : substr(s, 1, w - 1) "…"
    }
    n = cells(s)
    if (n <= w) return s sprintf("%" (w - n) "s", "")
    out = ""; n = 0
    for (i = 1; i <= length(s); i++) { c = substr(s, i, 1); cw = cells(c); if (n + cw > w - 1) break; out = out c; n += cw }
    return out "…" sprintf("%" (w - 1 - n) "s", "")
  }
'
# fzx::cells <text> <var>: the same for bash, no fork: the columns the text takes on screen
fzx::cells() {
  # a local LC_ALL is put back on return; printable ASCII is a column a character
  local LC_ALL=C _n
  _n="${#1}"
  if [[ "$1" == *[!\ -~]* ]]; then
    LC_ALL=C.UTF-8
    _n="${1//[$_fzx_wide]/}"
    _n=$((${#1} * 2 - ${#_n}))
    local _z="${1//[$_fzx_zero]/}"
    _n=$((_n - ${#1} + ${#_z}))
  fi
  printf -v "$2" '%s' "$_n"
}
# fzx::cell_pad [-k] <text> <width> <var>: the text padded to that many columns, or cut to them with an ellipsis (-k:
# kept whole when it is longer). printf's %-Ns pads by bytes
fzx::cell_pad() {
  local _keep="" _cn _cw _i _ch _cut="" _sum=0
  [[ "$1" == -k ]] && _keep=1 && shift
  fzx::cells "$1" _cn
  if ((_cn <= $2)) || [[ -n "$_keep" ]]; then
    printf -v "$3" '%s%*s' "$1" "$(($2 > _cn ? $2 - _cn : 0))" ""
    return
  fi
  local LC_ALL=C.UTF-8
  for ((_i = 0; _i < ${#1}; _i++)); do
    _ch="${1:_i:1}"
    fzx::cells "$_ch" _cw
    ((_sum + _cw > $2 - 1)) && break
    _cut+="$_ch" _sum=$((_sum + _cw))
  done
  printf -v "$3" '%s…%*s' "$_cut" "$(($2 - 1 - _sum))" ""
}
# and for jq (prepend it to the program): cells, cell_pad($w), and cell_padm($w), cut in its middle, for names that
# differ at their end. The ranges are FZX_AWK_CELLS'
# shellcheck disable=SC2016,SC2034  # jq, not shell; read by the sources
FZX_JQ_CELLS='
  def _cell_w: if . < 768 then 1
    elif . <= 879 or (. >= 8203 and . <= 8207) or (. >= 8400 and . <= 8447) or (. >= 65024 and . <= 65039) then 0
    elif (. >= 4352 and . <= 4447) or (. >= 11904 and . <= 12350) or (. >= 12353 and . <= 42191) or (. >= 44032 and . <= 55203)
      or (. >= 63744 and . <= 64255) or (. >= 65072 and . <= 65103) or (. >= 65280 and . <= 65376) or (. >= 65504 and . <= 65510)
      or (. >= 127744 and . <= 128591) or (. >= 129280 and . <= 129535) or (. >= 129648 and . <= 129791)
      or (. >= 131072 and . <= 262141) then 2 else 1 end;
  def cells: reduce (explode[] | _cell_w) as $c (0; . + $c);
  def _spaces($n): [range(0; $n) | " "] | join("");
  def _cell_take($w): reduce explode[] as $c ([0, [], true];
    if .[2] | not then . elif .[0] + ($c | _cell_w) > $w then .[2] = false else [.[0] + ($c | _cell_w), .[1] + [$c], true] end) | .[1] | implode;
  def _rev: explode | reverse | implode;
  def _cell_cut($w; $back): _cell_take($w - 1 - $back) as $a | (_rev | _cell_take($back) | _rev) as $b |
    $a + "…" + $b + _spaces($w - 1 - ($a | cells) - ($b | cells));
  def cell_pad($w): cells as $n | if $n > $w then _cell_cut($w; 0) else . + _spaces($w - $n) end;
  def cell_padm($w): cells as $n | if $n > $w then _cell_cut($w; $w - ($w / 2 | floor) - 1) else . + _spaces($w - $n) end;
'
# fzx::note_row [-z] <id fields> <message>: a row saying why the list is empty, or what to type: that many empty
# fields (the rows' ids), then the message, dim. After any header row. Its ids are empty, so `fzx rows` skips it
# and an action or preview gets what it gets on an empty list (an add still works; a preview of an empty id draws
# nothing). Failures are not notes: a source that fails says why in the footer (exit non-zero, reason on stderr)
fzx::note_row() {
  local _end=$'\n' _row
  [[ "$1" == -z ]] && _end=$'\0' && shift
  fzx::_note_text "$1" "$2" _row
  printf '%s%s' "$_row" "$_end"
}
# fzx::or_note [-z] [-h N] <id fields> <message>: stdin to stdout, or the note row when nothing came (one awk, however
# long the list). The note says why a list is empty; print any header row before it, outside the pipe, or say with -h
# how many header rows come first in the list: the note follows them when nothing else does (none of them: no list)
fzx::or_note() {
  local _rs='\n' _row _head=0
  [[ "$1" == -z ]] && _rs='\0' && shift
  [[ "$1" == -h ]] && _head="$2" && shift 2
  fzx::_note_text "$1" "$2" _row
  # the row through the environment: -v would read its backslashes as escapes
  _FZX_NOTE="$_row" LC_ALL=C awk -v RS="$_rs" -v ORS="$_rs" -v head="$_head" '{ print } END { if (NR == head) print ENVIRON["_FZX_NOTE"] }'
}
# fzx::noted [-h N] <id fields> <message> <command...>: the command's rows through fzx::or_note, with its exit status: a
# command that fails has no note, its message on stderr says why
fzx::noted() {
  local _row _head=0
  [[ "$1" == -h ]] && _head="$2" && shift 2
  fzx::_note_text "$1" "$2" _row
  # the status as the last row: a pipe does not carry it to the awk before it prints
  { "${@:3}"; printf '\036%d\n' "$?"; } |
    _FZX_NOTE="$_row" LC_ALL=C awk -v head="$_head" '
      # (after a last row without a line break, on the same line)
      match($0, /\036[0-9]+$/) { rc = substr($0, RSTART + 1) + 0; $0 = substr($0, 1, RSTART - 1); if ($0 == "") next }
      { print; n++ }
      END { if (rc == 0 && n + 0 == head) print ENVIRON["_FZX_NOTE"]; exit rc }'
}
# fzx::count_rows: how many of the rows on stdin are items: not a note row (fzx::or_note), whose first field is empty
fzx::count_rows() { LC_ALL=C awk -F'\t' '$1 != "" { n++ } END { print n + 0 }'; }
fzx::_note_text() {
  local _ids="" _i
  for ((_i = 0; _i < $1; _i++)); do _ids+=$'\t'; done
  if fzx::no_color; then
    printf -v "$3" '%s%s' "$_ids" "$2"
  else
    printf -v "$3" '%s\e[%sm%s\e[0m' "$_ids" "${FZX_COLORS[dim]:-38;5;244}" "$2"
  fi
}

# print an error, log it when logging is loaded, and exit: fzx::die <code> <message>
fzx::die() {
  local code="$1"
  shift
  declare -F fzx::log > /dev/null && fzx::log error "$*"
  printf 'fzx: %s\n' "$*" >&2
  exit "$code"
}

# print the directory of a module found in FZX_MODULE_PATH
fzx::module_find() {
  local name="$1" dir
  [[ "$name" =~ ^[A-Za-z0-9_-]+$ ]] || return 1
  local IFS=:
  for dir in $FZX_MODULE_PATH; do
    if [[ -f "$dir/$name/module.sh" ]]; then
      printf '%s\n' "$dir/$name"
      return 0
    fi
  done
  return 1
}

# fzx::moved <target var> [args array var]: a module's mode that went elsewhere, by the module's moved.tsv ("MODE TARGET
# [ARGS...]", split on blanks): the target becomes the new one, its arguments come before the ones given. Nothing for a
# mode that did not move
fzx::moved() {
  local -n _mv_t="$1"
  local _mv_dir _mv_args=()
  [[ "$_mv_t" == *:* ]] && _mv_dir="$(fzx::module_find "${_mv_t%%:*}")" && [[ -f "$_mv_dir/moved.tsv" ]] || return 0
  while read -ra _mv_args; do
    [[ "${_mv_args[0]:-}" == "${_mv_t#*:}" ]] || continue
    _mv_t="${_mv_args[1]}"
    _mv_args=("${_mv_args[@]:2}")
    if [[ -n "${2:-}" ]]; then
      local -n _mv_a="$2"
      _mv_a=("${_mv_args[@]}" "${_mv_a[@]}")
    fi
    return 0
  done < "$_mv_dir/moved.tsv"
}

# fzx::comp_all: true while `fzx _man` asks for every component (FZX_COMPONENTS_ALL=1): computed
# components.tsv tables then print their rows as if each tool or file they check for were there, so the man
# page does not depend on what the machine building it has installed
fzx::comp_all() { [[ "${FZX_COMPONENTS_ALL:-}" == 1 ]]; }

# true when running under fzx (with a session), false when a module runs standalone
# between an action's arguments and what its confirm names (lib/actions.sh, FZX_CONFIRM_ITEMS)
# shellcheck disable=SC2034  # read by lib/actions.sh and lib/callback.sh
FZX_CONFIRM_SEP=--fzx-confirm--
fzx::in_session() { [[ -z "${FZX_STANDALONE:-}" ]]; }

# fzx::tmux_has_new_pane: this tmux makes floating panes (new-pane, tmux next-3.9). An older one's
# list-commands prints nothing and succeeds for a command it does not know (3.4), so the usage line answers
fzx::tmux_has_new_pane() { [[ "$(command tmux list-commands new-pane 2> /dev/null)" == new-pane* ]]; }

# fzx::tmux_literal <text> <var>: the text for an argument tmux expands as a format (the -c and -n of new-window,
# split-window, new-pane and new-session), so that it comes out as it is: a directory named x#(cmd) runs nothing.
# A # is doubled, except right before a [, where tmux keeps every # it is given
fzx::tmux_literal() {
  local _t="$1" _o="" _r
  while [[ "$_t" == *'#'* ]]; do
    _o+="${_t%%#*}"
    _t="#${_t#*#}"
    _r="${_t%%[!#]*}"
    _t="${_t#"$_r"}"
    [[ "$_t" == '['* ]] || _r+="$_r"
    _o+="$_r"
  done
  printf -v "$2" '%s' "$_o$_t"
}

# called at the end of every module.sh; runs the module standalone when module.sh is executed directly
fzx::module_main() {
  [[ "${BASH_SOURCE[1]}" == "$0" ]] || return 0
  fzx::require log config opts run
  fzx::run_standalone "$(cd "$(dirname "${BASH_SOURCE[1]}")" && pwd)" "$@"
}
