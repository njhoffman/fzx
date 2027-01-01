#!/usr/bin/env bash
# sandbox source: rows "id<TAB>display<TAB>name".
#   options: fzf's long options from `fzf --man` (OPTIONS, by section), each with its argument, whether fzf
#            changes it while running (SANDBOX_LIVE: its change- or toggle- action) and the value set
#   actions: AVAILABLE ACTIONS, with their default keys or note; an action taking an argument ends in (...)
#   events:  the target's event log, newest first (id: the line number)
#   changes: fzf's changelog from the installed version back: a row per entry (VERSION#N), then one per fenced
#            example in it (VERSION#N.M). Fetched once per fzf version, from its tag
# Toggles: set (options set only), live (options fzf changes while running only), examples (changes: only those).
# Under fzx the source also keeps the target: an fzf with --listen in a tmux split beside this pane, started
# from the options set (sandbox::target_ensure), and a watcher in the session's background job that reloads
# the events list as lines arrive and closes the split when the session ends (sandbox::watch).
# The man page and its tables are read once per fzf version into $FZX_CACHE_DIR/sandbox.

SANDBOX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# options fzf changes while running: "option<TAB>action<TAB>kind". value: the action takes the value
# (change-prompt:VALUE); toggle: setting the flag flips the action's state, unsetting flips it back (an
# optional argument given, --wrap=word, relaunches instead). test/sandbox.bats checks each against fzf --man
SANDBOX_LIVE='prompt	change-prompt	value
header	change-header	value
header-lines	change-header-lines	value
ghost	change-ghost	value
pointer	change-pointer	value
multi	change-multi	value
nth	change-nth	value
with-nth	change-with-nth	value
preview	change-preview	value
preview-window	change-preview-window	value
border-label	change-border-label	value
list-label	change-list-label	value
input-label	change-input-label	value
header-label	change-header-label	value
preview-label	change-preview-label	value
info-command	change-info-command	value
query	change-query	value
wrap	toggle-wrap	toggle
no-sort	toggle-sort	toggle
track	toggle-track	toggle
no-multi-line	toggle-multi-line	toggle
raw	toggle-raw	toggle
no-input	toggle-input	toggle
no-hscroll	toggle-hscroll	toggle'

# sandbox::dir: where this sandbox keeps its options, input, event log and the target's socket
sandbox::dir() {
  local d
  if [[ -n "${FZX_SESSION_DIR:-}" ]]; then d="$FZX_SESSION_DIR/sandbox"; else d="$FZX_STATE_DIR/sandbox"; fi
  mkdir -p -- "$d" && printf '%s' "$d"
}

# sandbox::cache <name>: a file of the man page's tables for the installed fzf, built when missing
#   man.txt (the page as text), options.tsv (option arg section summary), actions.tsv (action note-or-keys),
#   events (one event a line)
sandbox::cache() {
  local v dir man tmp
  v="$(command fzf --version 2> /dev/null | cut -d' ' -f1)"
  [[ -n "$v" ]] || { printf 'sandbox: fzf is not installed\n' >&2; return 2; }
  dir="$FZX_CACHE_DIR/sandbox/$v"
  man="$dir/man.txt"
  if [[ ! -s "$man" || ! -s "$dir/options.tsv" ]]; then
    mkdir -p -- "$dir" || return
    fzx::mktemp tmp || return 1
    MANWIDTH=200 command fzf --man 2> /dev/null | command col -bx > "$tmp" || :
    grep -q 'AVAILABLE ACTIONS' "$tmp" || {
      rm -f -- "$tmp"
      printf 'sandbox: fzf --man gives no page (fzf before 0.53, or man missing)\n' >&2
      return 2
    }
    mv -f -- "$tmp" "$man"
    sandbox::_parse_options "$man" > "$dir/options.tsv"
    sandbox::_parse_actions "$man" > "$dir/actions.tsv"
    sandbox::_parse_events "$man" > "$dir/events"
  fi
  printf '%s/%s' "$dir" "$1"
}

# sandbox::_parse_options <man text>: "option<TAB>arg<TAB>section<TAB>summary" per long option, first seen
# wins (the summary: the first line of its text, up to its first sentence)
sandbox::_parse_options() {
  awk '
    /^OPTIONS/ { on = 1; next }
    on && /^[A-Z]/ { exit }
    !on { next }
    /^   [A-Z][A-Z \/]+$/ { sec = $0; sub(/^ +/, "", sec); sub(/ +$/, "", sec); next }
    /^       [-+]/ {
      want = 0
      if (!match($0, /--[a-z0-9-]+(\[?=[^ ]*)?/)) next
      tok = substr($0, RSTART + 2, RLENGTH - 2)
      cut = index(tok, "="); b = index(tok, "["); if (b && (!cut || b < cut)) cut = b
      name = cut ? substr(tok, 1, cut - 1) : tok
      arg = substr(tok, length(name) + 1)
      if (name in seen) next
      seen[name] = 1; want = 1; n++; N[n] = name; A[n] = arg; S[n] = sec; D[n] = ""
      next
    }
    want && /^              [^ ]/ && D[n] == "" {
      d = $0; sub(/^ +/, "", d); if (match(d, /\. /)) d = substr(d, 1, RSTART)
      if (length(d) > 100) d = substr(d, 1, 97) "..."
      D[n] = d
    }
    END { for (i = 1; i <= n; i++) printf "%s\t%s\t%s\t%s\n", N[i], (A[i] == "" ? "-" : A[i]), S[i], D[i] }' "$1"
}

# sandbox::_parse_actions <man text>: "action<TAB>note or default keys" per AVAILABLE ACTIONS row
sandbox::_parse_actions() {
  awk '
    /^[ \t]*ACTION:/ { on = 1; next }
    on && /^ {0,4}[A-Z]/ { exit }
    on && /^[ \t]+[a-z]/ {
      line = $0; sub(/^[ \t]+/, "", line)
      act = line; sub(/[ \t].*/, "", act)
      rest = substr(line, length(act) + 1); sub(/^[ \t]+/, "", rest); gsub(/[ \t]+/, " ", rest)
      if (!(act in seen)) { seen[act] = 1; printf "%s\t%s\n", act, rest }
    }' "$1"
}

# sandbox::_parse_events <man text>: the AVAILABLE EVENTS names (every(N), which needs an interval, left out)
sandbox::_parse_events() {
  awk '
    /^ *AVAILABLE EVENTS:/ { on = 1; next }
    on && /^ *AVAILABLE ACTIONS:/ { exit }
    on && /^       [a-z][a-z-]*$/ { e = $1; if (!(e in seen)) { seen[e] = 1; print e } }' "$1"
}

# sandbox::changes_cache <var>: the directory with changelog.md and changes.tsv for the installed fzf, fetched
# when missing: the version's tag, else (a development build) the main branch
sandbox::changes_cache() {
  local _v _dir _tmp _ref _url=https://raw.githubusercontent.com/junegunn/fzf
  _v="$(command fzf --version 2> /dev/null | cut -d' ' -f1)"
  [[ "$_v" =~ ^[0-9]+(\.[0-9]+)+$ ]] || { printf 'sandbox: fzf --version gives no version\n' >&2; return 2; }
  # 0.77 is the tag v0.77.0
  [[ "$_v" == *.*.* ]] || _v+=".0"
  _dir="$FZX_CACHE_DIR/sandbox/changes-$_v"
  if [[ ! -s "$_dir/changes.tsv" ]]; then
    mkdir -p -- "$_dir" || return
    fzx::mktemp _tmp || return 1
    for _ref in "v$_v" "$_v" master; do
      # text from the network: no control characters reach the terminal or an example
      command curl -fsSL -m 10 "$_url/$_ref/CHANGELOG.md" 2> /dev/null |
        LC_ALL=C tr -d '\000-\010\013-\037\177' | LC_ALL=C sed 's/\xc2[\x80-\x9f]//g' > "$_tmp"
      sandbox::_parse_changes "$_v" "$_tmp" > "$_tmp.tsv"
      [[ -s "$_tmp.tsv" ]] && break
    done
    if [[ ! -s "$_tmp.tsv" ]]; then
      rm -f -- "$_tmp" "$_tmp.tsv"
      printf 'sandbox: the changelog of fzf %s could not be fetched\n' "$_v" >&2
      return 1
    fi
    mv -f -- "$_tmp" "$_dir/changelog.md" && mv -f -- "$_tmp.tsv" "$_dir/changes.tsv" || return
  fi
  printf -v "$1" '%s' "$_dir"
}

# sandbox::_parse_changes <installed version> <changelog>: "id<TAB>entry|sh|text<TAB>version<TAB>first line
# <TAB>last line<TAB>text" per entry (a bullet or a heading with what follows it) and per fenced example in it
# (its lines without the fences; sh: one the target can run), versions after the installed one left out
sandbox::_parse_changes() {
  awk -v have="$1" '
    function newer(a, b,  x, y, i) {
      split(a, x, "."); split(b, y, ".")
      for (i = 1; i <= 4; i++) if (x[i] + 0 != y[i] + 0) return x[i] + 0 > y[i] + 0
      return 0
    }
    # an entry ends where its last line of text is
    function done(  i) {
      if (!open) return
      printf "%s#%d\tentry\t%s\t%d\t%d\t%s\n", ver, n, ver, first, last, title
      for (i = 1; i <= m; i++) printf "%s#%d.%d\t%s\t%s\t%d\t%d\t%s\n", ver, n, i, EK[i], ver, EF[i], EL[i], ET[i]
      open = 0
    }
    function start(text) { done(); open = 1; n++; m = 0; first = NR; title = text }
    { gsub(/\t/, "  "); line = $0 }
    # a version is a line of its own, underlined; it also ends a fence left open
    /^---+$/ && prev ~ /^[0-9]+\.[0-9.]+(-[0-9]+)?$/ {
      if (open && first == NR - 1) open = 0
      fence = 0; done(); ver = prev; n = 0; skip = newer(ver, have); prev = ""; next
    }
    { was = prev; prev = $0 }
    ver == "" || skip { next }
    /^ *```/ {
      # one with a language always opens: a fence before it was left open
      if (!fence || $0 ~ /```[a-z]/) {
        lang = $0; sub(/^ *```/, "", lang); fence = 1; ef = NR + 1; et = ""
        next
      }
      fence = 0
      if (open && NR > ef) {
        m++; EF[m] = ef; EL[m] = NR - 1; ET[m] = et; last = NR
        EK[m] = (lang == "" || lang == "sh" || lang == "bash") ? "sh" : "text"
      }
      next
    }
    # an example is named by its first line that is no comment
    fence { t = $0; sub(/^ +/, "", t); if (t != "" && (et == "" || (et ~ /^#/ && t !~ /^#/))) et = t; next }
    /^ *$/ { next }
    /^[0-9]+\.[0-9.]+(-[0-9]+)?$/ && was ~ /^ *$/ { done(); next }
    /^[-*] / { start(substr($0, 3)); last = NR; next }
    /^#+ / { t = $0; sub(/^#+ /, "", t); start(t); last = NR; next }
    !open { start($0) }
    { last = NR }
    END { if (!skip) done() }' "$2"
}

# sandbox::change <id> <var>: its row in changes.tsv
sandbox::change() {
  local _d _row
  sandbox::changes_cache _d || return
  _row="$(awk -F'\t' -v id="$1" '$1 == id { print; f = 1; exit } END { exit !f }' "$_d/changes.tsv")" || return 1
  printf -v "$2" '%s' "$_row"
}

# sandbox::example <id> <var>: an example's code, the indent of its fence taken off
sandbox::example() {
  local _d _line _k _f _l
  sandbox::change "$1" _line || return
  IFS=$'\t' read -r _ _k _ _f _l _ <<< "$_line"
  [[ "$_k" != entry ]] || return 1
  sandbox::changes_cache _d || return
  printf -v "$2" '%s' "$(awk -v f="$_f" -v l="$_l" '
    NR == f - 1 { match($0, /^ */); ind = RLENGTH }
    NR >= f && NR <= l { match($0, /^ */); print substr($0, (RLENGTH < ind ? RLENGTH : ind) + 1) }
    NR > l { exit }' "$_d/changelog.md")"
}

# sandbox::run_example <code>: in the target's split, instead of the target, which a relaunch brings back
sandbox::run_example() {
  local dir lk
  dir="$(sandbox::dir)"
  [[ -n "${TMUX:-}" ]] || { printf 'sandbox: an example runs in a tmux split; this is not in tmux\n' >&2; return 1; }
  fzx::require keys
  fzx::action_hint action relaunch lk alt-l
  printf '%s\n' "$1" > "$dir/example.sh"
  {
    printf '#!/usr/bin/env bash\n# an example of the changelog, written by fzx (modules/sandbox)\n'
    printf 'cd %q || exit\n' "${SANDBOX_CWD:-$PWD}"
    # shellcheck disable=SC2016  # expanded by the split's bash
    printf 'unset ${!FZX_@}\n'
    [[ -f "$dir/bare" ]] && printf 'unset FZF_DEFAULT_OPTS FZF_DEFAULT_OPTS_FILE\n'
    printf 'bash %q\n' "$dir/example.sh"
    printf 'printf '"'"'\n(example ended %%s: %s in the sandbox brings the target back)\n'"'"' "$?"\nread -r _\n' "$lk"
  } > "$dir/target.sh"
  # nothing listens there while it runs
  rm -f -- "$dir/t.sock"
  sandbox::log example "${1%%$'\n'*}"
  sandbox::respawn
}

# sandbox::live <option> <var>: "action<TAB>kind" when fzf changes the option while running
sandbox::live() {
  local _l
  _l="$(awk -F'\t' -v o="$1" '$1 == o { print $2 "\t" $3; exit }' <<< "$SANDBOX_LIVE")"
  printf -v "$2" '%s' "$_l"
  [[ -n "$_l" ]]
}

# the options set, in the order they were: "option<TAB>has value (0 1)<TAB>value" lines in $dir/opts

# sandbox::opt_get <option> <var>: its value (empty for a flag); fails when it is not set
sandbox::opt_get() {
  local _f _line
  _f="$(sandbox::dir)/opts"
  [[ -f "$_f" ]] || return 1
  _line="$(awk -F'\t' -v o="$1" '$1 == o { print; f = 1; exit } END { exit !f }' "$_f")" || return 1
  printf -v "$2" '%s' "${_line#*$'\t'*$'\t'}"
}

# sandbox::opt_set <option> <has value> [value]: set (in place when it was, else last)
sandbox::opt_set() {
  local f tmp
  f="$(sandbox::dir)/opts"
  fzx::mktemp tmp || return 1
  {
    [[ -f "$f" ]] && SANDBOX_LINE="$1"$'\t'"$2"$'\t'"${3:-}" awk -F'\t' -v o="$1" '
      BEGIN { line = ENVIRON["SANDBOX_LINE"] } # (-v would read its backslashes)
      $1 == o { print line; done = 1; next } { print } END { if (!done) print line }' "$f" ||
      printf '%s\t%s\t%s\n' "$1" "$2" "${3:-}"
  } > "$tmp" && mv -f -- "$tmp" "$f"
}

# sandbox::opt_unset <option>
sandbox::opt_unset() {
  local f tmp
  f="$(sandbox::dir)/opts"
  [[ -f "$f" ]] || return 0
  fzx::mktemp tmp || return 1
  awk -F'\t' -v o="$1" '$1 != o' "$f" > "$tmp" && mv -f -- "$tmp" "$f"
}

# sandbox::opt_args <var>: the options set as fzf's arguments (--name=value, --name)
sandbox::opt_args() {
  local -n _oa_out="$1"
  local _oa_f _o _h _v
  _oa_out=()
  _oa_f="$(sandbox::dir)/opts"
  [[ -f "$_oa_f" ]] || return 0
  while IFS=$'\t' read -r _o _h _v; do
    [[ -n "$_o" ]] || continue
    if [[ "$_h" == 1 ]]; then _oa_out+=("--$_o=$_v"); else _oa_out+=("--$_o"); fi
  done < "$_oa_f"
}

# sandbox::sample [--read0]: the target's default list: tab-separated fields with ANSI colors, a few long
# lines and, with --read0, items that span lines (NUL-terminated)
sandbox::sample() {
  local i state c nul=0 r=$'\e[0m' names=(alpha bravo charlie delta echo foxtrot golf hotel india juliet)
  [[ "${1:-}" == --read0 ]] && nul=1
  for ((i = 1; i <= 120; i++)); do
    case $((i % 4)) in
      0) state=running c=$'\e[32m' ;;
      1) state=stopped c=$'\e[31m' ;;
      2) state=paused c=$'\e[33m' ;;
      *) state=queued c=$'\e[36m' ;;
    esac
    printf '%03d\t%s-%d\t%s%s%s\t/srv/%s/item-%03d.log' "$i" "${names[i % 10]}" "$i" "$c" "$state" "$r" "${names[i % 10]}" "$i"
    ((i % 17 == 0)) && printf '\t%s' "a long line that runs well past the edge of the list, to try --wrap, --no-hscroll, --ellipsis and --freeze-left on"
    ((nul && i % 5 == 0)) && printf '\n    second line of item %d\n    third line' "$i"
    if ((nul)); then printf '\0'; else printf '\n'; fi
  done
}

# sandbox::input_cmd <var>: the shell command the target's list comes from ($dir/input: sample, files, ps, or
# "cmd<TAB>COMMAND")
sandbox::input_cmd() {
  local _in="" _f _o=""
  _f="$(sandbox::dir)/input"
  [[ -f "$_f" ]] && _in="$(< "$_f")"
  case "$_in" in
    files) printf -v "$1" '%s' 'command -v fd > /dev/null && fd --type f --color always || find . -type f' ;;
    ps) printf -v "$1" '%s' 'ps -eo pid,user,%cpu,%mem,etime,args --sort=-%cpu' ;;
    cmd$'\t'*) printf -v "$1" '%s' "${_in#cmd$'\t'}" ;;
    *)
      # with --read0 set, the sample's items are NUL-terminated and some span lines
      sandbox::opt_get read0 _o && _o=" --read0"
      printf -v "$1" '%q --sample%s' "$SANDBOX_MODULE_DIR/source.sh" "$_o"
      ;;
  esac
}

# sandbox::log <event> [detail]: a line in the event log ($dir/events): time, event, detail
sandbox::log() {
  printf '%s\t%s\t%s\n' "$(date +%H:%M:%S.%3N)" "$1" "${2:-}" >> "$(sandbox::dir)/events"
}

# sandbox::write_target: $dir/target.sh, the target's command: the input piped into fzf --listen with a bind
# per event that logs it (chained before the user's own bind on that event, so both run) and the options set
sandbox::write_target() {
  local dir input args=() binds=() e o merged=() q line=""
  dir="$(sandbox::dir)"
  sandbox::input_cmd input
  sandbox::opt_args args
  # a --bind of the user's on exactly one event is merged with the logging one
  # (an event of the list: a key's bind is passed on as it is)
  declare -A own=() event=()
  while IFS= read -r e; do [[ -n "$e" ]] && event[$e]=1; done < "$(sandbox::cache events)"
  for o in "${args[@]}"; do
    [[ "$o" =~ ^--bind=([a-z-]+):(.*)$ && -n "${event[${BASH_REMATCH[1]}]:-}" ]] && own[${BASH_REMATCH[1]}]="${BASH_REMATCH[2]}" && continue
    merged+=("$o")
  done
  while IFS= read -r e; do
    [[ -n "$e" ]] || continue
    printf -v q '%q' "$dir/log.sh"
    line="$e:execute-silent(bash $q $e)"
    [[ "$e" == load ]] && line+="+transform(bash $q restore)"
    [[ -n "${own[$e]:-}" ]] && line+="+${own[$e]}"
    binds+=("--bind=$line")
  done < "$(sandbox::cache events)"
  # log.sh: the event with the target's query, match count and position (fzf's environment for execute);
  # "restore": the position to go back to after a relaunch, once
  cat > "$dir/log.sh" << 'EOF'
dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ "$1" == restore ]]; then
  [[ -f "$dir/restore" ]] && { printf 'pos(%s)' "$(< "$dir/restore")"; rm -f -- "$dir/restore"; }
  exit 0
fi
printf '%s\t%s\tq=%s  %s/%s  pos %s\n' "$(date +%H:%M:%S.%3N)" "$1" "$FZF_QUERY" "${FZF_MATCH_COUNT:-}" \
  "${FZF_TOTAL_COUNT:-}" "${FZF_POS:-}" >> "$dir/events"
EOF
  {
    printf '#!/usr/bin/env bash\n# the sandbox target, written by fzx (modules/sandbox); relaunched on each change\n'
    printf 'cd %q || exit\n' "${SANDBOX_CWD:-$PWD}"
    # fzx's own variables are not the target's; with "bare", neither are the user's fzf defaults
    # shellcheck disable=SC2016  # expanded by the target's bash
    printf 'unset ${!FZX_@}\n'
    [[ -f "$dir/bare" ]] && printf 'unset FZF_DEFAULT_OPTS FZF_DEFAULT_OPTS_FILE\n'

    printf '{ %s; } | fzf --listen=%q' "$input" "$dir/t.sock"
    printf ' %q' "${binds[@]}" "${merged[@]}"
    local lk
    fzx::require keys
    fzx::action_hint action relaunch lk alt-l
    printf '\nprintf '"'"'\\n(fzf exited %%s: %s in the sandbox starts it again)\\n'"'"' "$?"\nread -r _\n' "$lk"
  } > "$dir/target.sh"
}

# sandbox::pane <var>: the target's tmux pane while it exists
sandbox::pane() {
  local _p="" _f
  _f="$(sandbox::dir)/pane"
  [[ -f "$_f" ]] && _p="$(< "$_f")"
  [[ -n "$_p" && "$(command tmux display-message -p -t "$_p" '#{pane_id}' 2> /dev/null)" == "$_p" ]] || return 1
  printf -v "$1" '%s' "$_p"
}

# sandbox::state <jq filter>: from the running target (GET on its socket)
sandbox::state() {
  local sock
  sock="$(sandbox::dir)/t.sock"
  [[ -S "$sock" ]] || return 1
  command curl -s -m 2 --unix-socket "$sock" http://localhost 2> /dev/null | command jq -r "$1 // empty" 2> /dev/null
}

# sandbox::relaunch: the target started again with the options set: in its split (made beside this pane when
# there is none), its query and cursor kept from the one it replaces
sandbox::relaunch() {
  # shellcheck disable=SC2034  # had: only whether --query is set
  local dir q pos had
  dir="$(sandbox::dir)"
  [[ -n "${TMUX:-}" ]] || { printf 'sandbox: the target runs in a tmux split; this is not in tmux\n' >&2; return 1; }
  q="$(sandbox::state .query)" pos="$(sandbox::state .position)"
  if [[ -n "$q" ]] && ! sandbox::opt_get query had; then
    # the typed query comes back as --query (dropped again by the next relaunch unless typed again)
    sandbox::opt_set query 1 "$q"
    sandbox::write_target
    sandbox::opt_unset query
  else
    sandbox::write_target
  fi
  [[ "$pos" =~ ^[0-9]+$ ]] && printf '%s' $((pos + 1)) > "$dir/restore"
  local opts=()
  sandbox::opt_args opts
  sandbox::log relaunch "${opts[*]}"
  sandbox::respawn
}

# sandbox::respawn: $dir/target.sh started in the target's split, which is made when there is none
sandbox::respawn() {
  local dir pane base
  dir="$(sandbox::dir)"
  if sandbox::pane pane; then
    command tmux respawn-pane -k -t "$pane" -- bash "$dir/target.sh"
  else
    base="${FZX_ORIGIN_PANE:-${TMUX_PANE:-}}"
    fzx::require sidepane
    pane="$(fzx::side_pane "$base" "${FZX_SANDBOX_WIDTH:-50%}" -d -P -F '#{pane_id}' -- bash "$dir/target.sh")" || return
    printf '%s' "$pane" > "$dir/pane"
  fi
}

# sandbox::send <action>: an fzf action to the target, logged as sent
sandbox::send() {
  local sock
  sock="$(sandbox::dir)/t.sock"
  if [[ ! -S "$sock" ]]; then
    local lk
    fzx::require keys
    fzx::action_hint action relaunch lk alt-l
    printf 'sandbox: the target is not running (%s starts it)\n' "$lk" >&2
    return 1
  fi
  sandbox::log sent "$1"
  command curl -s -m 2 --unix-socket "$sock" -X POST http://localhost --data-binary "$1" > /dev/null
}

# sandbox::target_ensure: under fzx in tmux, the target and the watcher running
sandbox::target_ensure() {
  [[ -n "${FZX_SESSION_DIR:-}" && -d "$FZX_SESSION_DIR/state" && -n "${TMUX:-}" ]] || return 0
  local pane
  sandbox::pane pane || sandbox::relaunch > /dev/null 2>&1
  fzx::require session
  fzx::bg_alive "$FZX_SESSION_DIR" && return 0
  setsid "$FZX_BIN" _cb transform watch < /dev/null > /dev/null 2>&1 &
  printf '%s' "$!" > "$FZX_SESSION_DIR/state/bg_pgid"
  # out of the job table: a bare wait in a subshell of this one would spin on it (bash 5.3)
  disown
}

# sandbox::watch <fzf socket>: the session's background job: while this screen is open, a reload of the
# events list (keeping the focus) whenever the log grows. It closes the target's split when it ends: stopped
# (the session's end, or leaving the screen: fzx::bg_stop, whose session directory may already be gone, so
# the pane id is kept here), or when the sandbox's fzf or fzx itself is gone
sandbox::watch() {
  local sock="$1" dir log size=-1 now act mode owner="" pane=""
  dir="$(sandbox::dir)" log="$dir/events"
  fzx::require opts
  act="reload-sync($(fzx::cb source))"
  fzx::_kv_get "$FZX_SESSION_DIR/meta/owner_pid" owner 2> /dev/null || owner=""
  [[ -f "$dir/pane" ]] && pane="$(< "$dir/pane")"
  trap 'sandbox::_close "$pane" "$dir"; exit 0' TERM INT
  while [[ -S "$sock" ]] && { [[ -z "$owner" ]] || kill -0 "$owner" 2> /dev/null; }; do
    sleep "${FZX_SANDBOX_INTERVAL:-1}" &
    wait $!
    [[ -f "$dir/pane" ]] && pane="$(< "$dir/pane")"
    now="$(stat -c %s -- "$log" 2> /dev/null || echo 0)"
    [[ "$now" == "$size" ]] && continue
    size="$now"
    mode=""
    fzx::state_get mode mode 2> /dev/null || :
    [[ "$mode" == events ]] || continue
    command curl -s -m 2 --unix-socket "$sock" -X POST http://localhost --data-binary "$act" > /dev/null 2>&1 || break
  done
  sandbox::_close "$pane" "$dir"
}

# sandbox::_close <pane> <dir>: the target's split closed (the directory is not made again when it is gone)
sandbox::_close() {
  [[ -n "$1" ]] && command tmux kill-pane -t "$1" 2> /dev/null
  [[ -d "$2" ]] && rm -f -- "$2/pane"
  return 0
}

sandbox::source() {
  local r=$'\e[0m' d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" cs=$'\e['"${FZX_COLORS[sandbox_set]:-38;5;114}m"
  local cl=$'\e['"${FZX_COLORS[sandbox_live]:-38;5;180}m" ce=$'\e['"${FZX_COLORS[sandbox_event]:-38;5;110}m"
  local cx=$'\e['"${FZX_COLORS[sandbox_sent]:-38;5;223}m" dir f
  [[ -n "${NO_COLOR:+x}" ]] && r="" d="" cs="" cl="" ce="" cx=""
  local changes
  f="$(sandbox::cache options.tsv)" || return
  dir="$(sandbox::dir)"
  sandbox::target_ensure
  case "${FZX_MODE:-options}" in
    options)
      [[ -f "$dir/opts" ]] || : > "$dir/opts"
      awk -F'\t' -v toggles=" ${FZX_TOGGLES:-} " -v live="$SANDBOX_LIVE" -v r="$r" -v d="$d" -v cs="$cs" -v cl="$cl" '
        BEGIN { n = split(live, ll, "\n"); for (i = 1; i <= n; i++) { split(ll[i], p, "\t"); L[p[1]] = 1 } }
        FILENAME == ARGV[1] { set[$1] = 1; val[$1] = ($2 == 1 ? $3 : ""); next }
        index(toggles, " set ") && !($1 in set) { next }
        index(toggles, " live ") && !($1 in L) { next }
        { mark = ($1 in set) ? cs "●" r : " "
          lv = ($1 in L) ? cl "live" r : "    "
          v = ($1 in set) ? "  " cs (val[$1] == "" ? "on" : val[$1]) r : ""
          printf "%s\t%s %-24s %s%-22s%s %s  %s%s%s%s\t%s\n", $1, mark, $1, d, ($2 == "-" ? "" : $2), r, lv, d, $4, r, v, $1 }' \
        "$dir/opts" "$f"
      ;;
    actions)
      awk -F'\t' -v r="$r" -v d="$d" '
        { printf "%s\t%-32s %s%s%s\t%s\n", $1, $1, d, $2, r, $1 }' "$(sandbox::cache actions.tsv)"
      ;;
    changes)
      sandbox::changes_cache changes 2> /dev/null || {
        fzx::note_row 1 "no changelog: it is fetched once per fzf version from github.com, which did not answer"
        return 0
      }
      awk -F'\t' -v toggles=" ${FZX_TOGGLES:-} " -v r="$r" -v d="$d" -v cl="$cl" '
        index(toggles, " examples ") && $2 == "entry" { next }
        { ex = $2 != "entry"
          printf "%s\t%s%-8s%s %s%s\t%s\n", $1, d, $3, r, (ex ? "    " ($2 == "sh" ? cl "▶" : d "·") r " " : ""), $6, $6 }' \
        "$changes/changes.tsv"
      ;;
    events)
      [[ -s "$dir/events" ]] || { fzx::note_row 1 "no events yet: the target fzf's event log, newest first"; return 0; }
      awk -F'\t' -v r="$r" -v d="$d" -v ce="$ce" -v cx="$cx" '
        { c = ($2 == "sent" || $2 == "relaunch" || $2 == "example") ? cx : ce
          L[NR] = sprintf("%d\t%s%s%s  %s%-13s%s %s\t%s", NR, d, $1, r, c, $2, r, $3, $2) }
        END { for (i = NR; i >= 1; i--) print L[i] }' "$dir/events"
      ;;
    *)
      printf 'sandbox: unknown mode: %s\n' "$FZX_MODE" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  [[ "${1:-}" == --sample ]] && { sandbox::sample "${@:2}"; exit 0; }
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$SANDBOX_MODULE_DIR" sandbox
  sandbox::source "$@"
}
