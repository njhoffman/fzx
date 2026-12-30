#!/usr/bin/env bats
# lib/output.sh: --to (a tmux pane, found once), --submit and --loop (the list stays open)

load test_helper

COUNTER_DIR="$(readlink -f "$BATS_TEST_DIRNAME/fixtures/modules/counter")"

setup() {
  setup_fzx
  stub_fzf
  CALLS="$BATS_TEST_TMPDIR/tmux.calls"
  # stub tmux: panes from $BATS_TEST_TMPDIR/panes ("ID LEFT TOP RIGHT BOTTOM FLOATING"); display-message
  # knows those ids; every call goes to tmux.calls, a buffer's text after its load-buffer line
  cat > "$BATS_TEST_TMPDIR/bin/tmux" << 'STUB'
#!/usr/bin/env bash
panes="$BATS_TEST_TMPDIR/panes"
{ printf '%s|' "$@"; echo; } >> "$BATS_TEST_TMPDIR/tmux.calls"
case "$1" in
  list-panes) cat "$panes" ;;
  display-message)
    t="${4:-}"
    awk -v t="$t" '$1 == t { print $1 }' "$panes"
    ;;
  load-buffer) { cat; printf '<END>\n'; } >> "$BATS_TEST_TMPDIR/tmux.calls" ;;
  # as tmux answers: a pane it cannot find, or (STUB_TMUX_DOWN) a server that does not answer
  has-session)
    [[ -n "${STUB_TMUX_DOWN:-}" ]] && { echo "lost server" >&2; exit 1; }
    awk -v t="$3" '$1 == t { f = 1 } END { exit !f }' "$panes" || { echo "can't find pane: $3" >&2; exit 1; }
    ;;
  # display-panes' usage line: tmux 3.9's has -P, an older one (STUB_TMUX_OLD) not
  list-commands)
    if [[ -n "${STUB_TMUX_OLD:-}" ]]; then echo 'display-panes (displayp) [-bN] [-d duration] [-t target-client] [template]'
    else echo 'display-panes (displayp) [-kNPZ] [-d duration] [-s source-window] [-t target-pane] [template]'; fi
    ;;
  display-panes) printf '%s' "${STUB_TMUX_PICK:-}" ;;
esac
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/tmux"
  # %1 is the left half; %2 above %3 on the right; %4 floats over them
  printf '%s\n' '%1 0 0 39 23 0' '%2 41 0 79 11 0' '%3 41 13 79 23 0' '%4 10 5 60 15 1' > "$BATS_TEST_TMPDIR/panes"
  export TMUX=/tmp/tmux-test,1,0 TMUX_PANE=%1
  unset FZX_OUTPUT_PANE FZX_OUTPUT_SUBMIT FZX_LOOP FZX_PRINT
}

libs() {
  load_libs log session opts output
}

@test "resolve: panes with a FZX_OUTPUT_SKIP_MARKS option (test-progress's) are passed over for the one beyond" {
  libs
  local p
  # Claude's pane %1 on the left, test-progress's %5 (marked: the stub's 7th column is the mark's #{?...})
  # between it and fzx's %2
  printf '%s\n' '%1 0 0 29 23 0 0' '%5 31 0 59 23 0 1' '%2 61 0 99 23 0 0' > "$BATS_TEST_TMPDIR/panes"
  TMUX_PANE=%2 fzx::output_resolve left "" p
  [ "$p" = %1 ]
  grep -q '#{?#{@test_progress},1,0}' "$CALLS"
  # an empty list leaves every pane in
  FZX_OUTPUT_SKIP_MARKS="" TMUX_PANE=%2 fzx::output_resolve left "" p
  [ "$p" = %5 ]
}

@test "resolve: a direction is the neighbour that way; floating panes are left out" {
  libs
  local p
  fzx::output_resolve right "" p
  [ "$p" = %2 ]
  TMUX_PANE=%3 fzx::output_resolve left "" p
  [ "$p" = %1 ]
  TMUX_PANE=%3 fzx::output_resolve up "" p
  [ "$p" = %2 ]
  TMUX_PANE=%2 fzx::output_resolve down "" p
  [ "$p" = %3 ]
  run fzx::output_resolve left "" p
  [ "$status" -eq 2 ]
  [[ "$output" == *"no pane left of %1"* ]]
  TMUX_PANE=%3 run fzx::output_resolve down "" p
  [ "$status" -eq 2 ]
}

@test "resolve: the right half's two panes: the one sharing more rows wins" {
  libs
  local p
  # %2 shares rows 0-11 with %1, %3 rows 13-23: %2
  fzx::output_resolve right "" p
  [ "$p" = %2 ]
  printf '%s\n' '%1 0 0 39 23 0' '%2 41 0 79 5 0' '%3 41 7 79 23 0' > "$BATS_TEST_TMPDIR/panes"
  fzx::output_resolve right "" p
  [ "$p" = %3 ]
}

@test "resolve: a pane id or tmux target; an unknown one, the pane fzf is in inline, or no tmux fail" {
  libs
  local p=""
  fzx::output_resolve %3 "" p
  [ "$p" = %3 ]
  run fzx::output_resolve %9 "" p
  [ "$status" -eq 2 ]
  [[ "$output" == *"no such pane"* ]]
  run fzx::output_resolve %1 "" p
  [ "$status" -eq 2 ]
  [[ "$output" == *"the pane fzf runs in"* ]]
  # from a popup the pane it was opened from is where the text goes (todos --paste from /todo-pop)
  fzx::output_resolve %1 popup p
  [ "$p" = %1 ]
  TMUX="" run fzx::output_resolve right "" p
  [ "$status" -eq 2 ]
  [[ "$output" == *"needs tmux"* ]]
}

@test "send: a bracketed paste through a buffer of its own; a delay hands it to the server" {
  libs
  fzx::output_send_pane %2 0 'one' 'two'
  run cat "$CALLS"
  [ "${lines[0]}" = "display-message|-p|-t|%2|#{pane_id}|" ]
  [[ "${lines[1]}" =~ ^load-buffer\|-b\|fzx-out-[0-9]+-[0-9]+\|-\|$ ]]
  [ "${lines[2]}" = one ]
  [ "${lines[3]}" = two ]
  # the text ends with a newline: the next thing typed starts a line of its own
  [ "${lines[4]}" = '<END>' ]
  [[ "${lines[5]}" =~ ^paste-buffer\|-p\|-d\|-b\|fzx-out-[0-9]+-[0-9]+\|-t\|%2\|$ ]]
  rm "$CALLS"
  fzx::output_send_pane %2 0.3 'x'
  run grep '^run-shell' "$CALLS"
  [[ "$output" =~ ^run-shell\|-b\|-d\|0.3\|tmux\ paste-buffer\ -p\ -d\ -b\ fzx-out-[0-9]+-[0-9]+\ -t\ %2\|$ ]]
}

@test "send: --submit presses Enter after the paste, with no newline at the text's end" {
  libs
  FZX_OUTPUT_SUBMIT=1 fzx::output_send_pane %2 0 'make test'
  run cat "$CALLS"
  [ "${lines[2]}" = 'make test<END>' ]
  [[ "${lines[3]}" == paste-buffer\|* ]]
  [ "${lines[4]}" = "send-keys|-t|%2|Enter|" ]
  rm "$CALLS"
  FZX_OUTPUT_SUBMIT=1 fzx::output_send_pane %2 0.3 'x'
  [[ "$(grep '^run-shell' "$CALLS")" == *" -t %2 && tmux send-keys -t %2 Enter|" ]]
}

@test "send: FZX_OUTPUT_NEWLINE=0 leaves the newline off without pressing Enter" {
  libs
  FZX_OUTPUT_NEWLINE=0 fzx::output_send_pane %2 0 'make test'
  run cat "$CALLS"
  [ "${lines[2]}" = 'make test<END>' ]
  ! grep -q send-keys "$CALLS" || false
}

@test "send: a pane that is gone, or not an id, fails; nothing selected sends nothing" {
  libs
  run fzx::output_send_pane %9 0 x
  [ "$status" -eq 1 ]
  [ "$output" = "pane %9 is gone" ]
  run fzx::output_send_pane left 0 x
  [ "$status" -eq 2 ]
  rm -f "$CALLS"
  fzx::output_send_pane %2 0
  [ ! -e "$CALLS" ]
}

@test "items: the accept template filled in per row: a field, fields with text between, the row, its index" {
  libs
  local out=() ph
  fzx::_output_items out '{3}' 0 4 -- 'a' 'b'
  [ "${#out[@]}" -eq 2 ] && [ "${out[0]}" = a ] && [ "${out[1]}" = b ] || false
  fzx::_output_items out '{1}:{2}' 0 4 -- f1 f2 10 20
  [ "${out[0]}" = f1:10 ] && [ "${out[1]}" = f2:20 ] || false
  fzx::_output_items out '#{n} {}!' 7 -- 'whole row'
  [ "${out[0]}" = '#7 whole row!' ]
  fzx::_output_items out '{1}' --
  [ "${#out[@]}" -eq 0 ]
  fzx::_output_placeholders '{1}:{2}' ph
  [ "$ph" = '{+n} -- {+s1} {+s2}' ]
  fzx::_output_placeholders '{n}' ph
  [ "$ph" = '{+n} --' ]
  FZX_OPTS=(--accept-nth=3)
  fzx::_output_template ph
  [ "$ph" = '{3}' ]
  FZX_OPTS=(--accept-nth '{1}:{2}')
  fzx::_output_template ph
  [ "$ph" = '{1}:{2}' ]
  FZX_OPTS=()
  fzx::_output_template ph
  [ "$ph" = '{}' ]
}

@test "binds: --loop sends on enter and stays; ctrl-] sends and closes; a picker" {
  run "$FZX" -m counter --loop --dry-run
  [ "$status" -eq 0 ]
  "$FZX" -m counter --loop > /dev/null
  [ "$(fzf_bind enter)" = "enter:transform($FZX _cb output loop items {+n} -- {+})" ]
  [ "$(fzf_binds 'ctrl-]' | tail -1)" = "ctrl-]:become($FZX _cb output once items {+n} -- {+})" ]
  [ "$(fzf_binds enter | wc -l)" -eq 1 ] || [[ "$(fzf_binds enter | tail -1)" == *"output loop"* ]]
  ! grep -q 'bound twice' "$LOG" || false
}

@test "binds: --to sends on enter and closes; --submit needs --to; the module's own enter is kept, and the footer says so" {
  "$FZX" -m counter --to right > /dev/null
  # enter asks the callback, which answers with the closing action while the loop is off (meta/output_close)
  [[ "$(fzf_binds enter | tail -1)" == "enter:transform($FZX _cb output loop items {+n} -- {+})" ]]
  [[ "$(fzf_binds 'ctrl-]' | tail -1)" == "ctrl-]:become($FZX _cb output once items"* ]]
  run "$FZX" -m counter --submit
  [ "$status" -eq 2 ]
  [[ "$output" == *"--submit needs --to"* ]]
  run "$FZX" -m counter --to %9
  [ "$status" -eq 2 ]
  COUNTER_BIND_ENTER=1 "$FZX" -m counter --to right --loop > /dev/null
  [ "$(fzf_binds enter | tail -1)" = "enter:accept" ]
  # and the footer says the flags do nothing here, once fzf starts
  [[ "$(fzf_binds start | grep 'binds enter')" == "start:+change-footer("*"✗ --to/--loop: counter binds enter itself"*")+bg-transform("* ]]
  COUNTER_BIND_ENTER=1 "$FZX" -m counter --loop > /dev/null
  [[ "$(fzf_binds start | grep 'binds enter')" == "start:+change-footer("*"m✗ --loop: counter binds enter itself"* ]]
  # a module that sends its picks has no such note
  "$FZX" -m counter --loop > /dev/null
  ! fzf_binds start | grep -q 'binds enter' || false
}

@test "binds: the target check on focus is unbound at start without a target, kept with one or under FZX_TRACE=focus" {
  "$FZX" -m counter --loop > /dev/null
  fzf_binds focus | grep -q '_cb output check'
  fzf_binds start | grep -qx 'start:+unbind(focus)'
  "$FZX" -m counter --to right > /dev/null
  ! fzf_binds start | grep -q 'unbind(focus)' || false
  FZX_TRACE=load,focus "$FZX" -m counter --loop > /dev/null
  ! fzf_binds start | grep -q 'unbind(focus)' || false
}

@test "--to= with an empty value fails as --to '' does" {
  run "$FZX" -m counter --to=
  [ "$status" -eq 2 ]
  [[ "$output" == *"--to requires a pane"* ]]
  run "$FZX" -m counter --to ""
  [ "$status" -eq 2 ]
}

@test "binds: a default action that prints is what goes out (history's insert)" {
  run "$FZX" -m history --loop --dry-run
  [[ "$output" == *"'enter:transform($FZX _cb output loop action insert {+s1})'"* ]]
}

@test "todos --paste PANE is --to PANE: enter pastes what the module's send action prints (FZX_OUTPUT_ACTION)" {
  "$FZX" -m todos --paste %2 > /dev/null
  # send prints the items' lines for the callback (test/todos.bats)
  [ "$(fzf_binds enter | tail -1)" = "enter:transform($FZX _cb output loop action send {+1} {+3})" ]
}

# claude_tmux: a tmux stub whose list-panes prints $BATS_TEST_TMPDIR/cpanes (id, command, directory, tab-separated)
# and whose display-message answers a pane's tty and floating flag (4th and 5th columns); ps answers fzx's tty
# with $STUB_TTY
claude_tmux() {
  cat > "$BATS_TEST_TMPDIR/bin/tmux" << 'STUB'
#!/usr/bin/env bash
{ printf '%s|' "$@"; echo; } >> "$BATS_TEST_TMPDIR/tmux.calls"
case "$1" in
  list-panes) cut -f1-3 "$BATS_TEST_TMPDIR/cpanes" ;;
  # a pane's tty (4th column) and floating flag (5th: a tmux 3.9 popup)
  display-message) awk -F'\t' -v t="$4" '$1 == t { print ($4 != "" ? $4 : $1) " " ($5 != "" ? $5 : 0) }' "$BATS_TEST_TMPDIR/cpanes" ;;
  has-session) awk -F'\t' -v t="$3" '$1 == t { f = 1 } END { exit !f }' "$BATS_TEST_TMPDIR/cpanes" ;;
esac
STUB
  printf '#!/usr/bin/env bash\necho " ${STUB_TTY:-pts/1}"\n' > "$BATS_TEST_TMPDIR/bin/ps"
  chmod +x "$BATS_TEST_TMPDIR/bin/tmux" "$BATS_TEST_TMPDIR/bin/ps"
}

@test "claude pane: the window's only Claude Code pane; with several, the one in this git project; never fzx's own" {
  libs
  claude_tmux
  local a="$BATS_TEST_TMPDIR/a" b="$BATS_TEST_TMPDIR/b" p
  git init -q "$a" && git init -q "$b" && mkdir -p "$a/sub"
  printf '%s\t%s\t%s\n' %1 zsh "$a" %2 claude "$b" %3 bash "$a" > "$BATS_TEST_TMPDIR/cpanes"
  fzx::output_claude_pane 0 "$a" p
  [ "$p" = %2 ]
  # two: the one whose directory is in dir's project (a subdirectory counts)
  printf '%s\t%s\t%s\n' %1 zsh "$a" %2 claude "$b" %3 claude "$a/sub" > "$BATS_TEST_TMPDIR/cpanes"
  p=""
  fzx::output_claude_pane 0 "$a" p
  [ "$p" = %3 ]
  # two in the same project, or none in it: none
  printf '%s\t%s\t%s\n' %1 zsh "$a" %2 claude "$a" %3 claude "$a/sub" > "$BATS_TEST_TMPDIR/cpanes"
  run fzx::output_claude_pane 0 "$a" p
  [ "$status" -eq 1 ]
  printf '%s\t%s\t%s\n' %1 zsh "$a" %2 claude "$b" %3 claude "$b" > "$BATS_TEST_TMPDIR/cpanes"
  run fzx::output_claude_pane 0 "$a" p
  [ "$status" -eq 1 ]
  # fzx's own pane is no target inline; in a popup over it, it is
  printf '%s\t%s\t%s\n' %1 claude "$a" %2 zsh "$a" > "$BATS_TEST_TMPDIR/cpanes"
  run fzx::output_claude_pane 0 "$a" p
  [ "$status" -eq 1 ]
  p=""
  fzx::output_claude_pane 1 "$a" p
  [ "$p" = %1 ]
}

@test "claude pane: a popup is fzx's popup or float, or a terminal other than TMUX_PANE's (tmux display-popup)" {
  libs
  claude_tmux
  printf '%s\t%s\t%s\t%s\n' %1 zsh /tmp /dev/pts/1 > "$BATS_TEST_TMPDIR/cpanes"
  fzx::output_in_popup popup
  fzx::output_in_popup float:right
  run fzx::output_in_popup ""
  [ "$status" -eq 1 ]
  STUB_TTY=pts/7 fzx::output_in_popup ""
  TMUX_PANE="" fzx::output_in_popup ""
  # tmux 3.9: the popup is a floating pane of its own, its terminal fzx's
  printf '%s\t%s\t%s\t%s\t%s\n' %1 zsh /tmp /dev/pts/1 1 > "$BATS_TEST_TMPDIR/cpanes"
  fzx::output_in_popup ""
}

@test "claude pane: the first launch sends there with --loop (in a popup without), once per tree; flags and the setting win" {
  load_libs log session opts output components actions
  claude_tmux
  export FZX_ICONS=none NO_COLOR=1 FZX_OUTPUT_CLAUDE=1
  printf '%s\t%s\t%s\t%s\n' %1 zsh "$PWD" /dev/pts/1 %2 claude "$PWD" /dev/pts/2 > "$BATS_TEST_TMPDIR/cpanes"
  fzx::session_create counter "$COUNTER_DIR"
  _FZX_ROOT_SESSION="$FZX_SESSION"
  FZX_OPTS=()
  fzx::output_binds counter 0
  [ "$FZX_OUTPUT_PANE" = %2 ] && [ "$FZX_LOOP" = 1 ] && [ "$FZX_PRINT" = 1 ] || false
  [ "$(< "$FZX_SESSION_DIR/state/output_pane")" = %2 ] && [ "$(< "$FZX_SESSION_DIR/state/output_loop")" = 1 ] || false
  printf '%s\n' "${FZX_OPTS[@]}" | grep -q -- "^enter:transform(.*_cb output loop items "
  # the loop key turned it off since: a relaunch of the tree keeps it off
  fzx::_kv_set "$FZX_SESSION_DIR/state/output_loop" 0
  unset FZX_OUTPUT_PANE FZX_LOOP FZX_PRINT
  fzx::output_binds counter 0
  [ "$FZX_LOOP" = 0 ]
  # a popup: the pane, no loop
  unset FZX_OUTPUT_PANE FZX_LOOP FZX_PRINT
  fzx::session_create counter "$COUNTER_DIR"
  _FZX_ROOT_SESSION="$FZX_SESSION"
  fzx::state_set placement popup
  fzx::output_binds counter 0
  [ "$FZX_OUTPUT_PANE" = %2 ] && [ "${FZX_LOOP:-0}" != 1 ] && [ ! -e "$FZX_SESSION_DIR/state/output_loop" ] || false
  # --loop given: still sent to the Claude pane
  unset FZX_OUTPUT_PANE FZX_LOOP FZX_PRINT
  export FZX_LOOP=1 FZX_PRINT=1
  fzx::session_create counter "$COUNTER_DIR"
  _FZX_ROOT_SESSION="$FZX_SESSION"
  fzx::output_binds counter 0
  [ "$FZX_OUTPUT_PANE" = %2 ] && [ "$FZX_LOOP" = 1 ] || false
  # --print alone, a target given, or the setting off: left alone
  local v
  for v in FZX_PRINT=1 FZX_OUTPUT_PANE=%5 FZX_OUTPUT_CLAUDE=0; do
    unset FZX_OUTPUT_PANE FZX_LOOP FZX_PRINT
    export FZX_OUTPUT_CLAUDE=1 "$v"
    fzx::session_create counter "$COUNTER_DIR"
    _FZX_ROOT_SESSION="$FZX_SESSION"
    fzx::output_binds counter 0
    [ "${FZX_OUTPUT_PANE:-}" != %2 ] || { echo "$v: sent to %2"; return 1; }
  done
  # a native install's binary, named by its version, is Claude Code too
  printf '%s\t%s\t%s\t%s\n' %1 zsh "$PWD" /dev/pts/1 %4 2.1.300 "$PWD" /dev/pts/4 > "$BATS_TEST_TMPDIR/cpanes"
  unset FZX_OUTPUT_PANE FZX_LOOP FZX_PRINT
  export FZX_OUTPUT_CLAUDE=1
  fzx::session_create counter "$COUNTER_DIR"
  _FZX_ROOT_SESSION="$FZX_SESSION"
  fzx::output_binds counter 0
  [ "$FZX_OUTPUT_PANE" = %4 ]
}

@test "loop by default (FZX_OUTPUT_LOOP=1): in a popup, with a --paste target and with no Claude pane; not for --print alone" {
  load_libs log session opts output components actions
  claude_tmux
  export FZX_ICONS=none NO_COLOR=1 FZX_OUTPUT_CLAUDE=1 FZX_OUTPUT_LOOP=1
  _launch() {
    unset FZX_OUTPUT_PANE FZX_LOOP FZX_PRINT
    [[ -z "${1:-}" ]] || export "$@"
    fzx::session_create counter "$COUNTER_DIR"
    _FZX_ROOT_SESSION="$FZX_SESSION"
    [[ -z "${PLACE:-}" ]] || fzx::state_set placement "$PLACE"
    fzx::output_binds counter 0
  }
  printf '%s\t%s\t%s\t%s\n' %1 zsh "$PWD" /dev/pts/1 %2 claude "$PWD" /dev/pts/2 > "$BATS_TEST_TMPDIR/cpanes"
  PLACE=popup _launch
  [ "$FZX_OUTPUT_PANE" = %2 ] && [ "$FZX_LOOP" = 1 ] && [ "$(< "$FZX_SESSION_DIR/state/output_loop")" = 1 ] || false
  PLACE=popup _launch FZX_OUTPUT_PANE=%3
  [ "$FZX_OUTPUT_PANE" = %3 ] && [ "$FZX_LOOP" = 1 ] || false
  : > "$BATS_TEST_TMPDIR/cpanes"
  _launch
  [ -z "${FZX_OUTPUT_PANE:-}" ] && [ "$FZX_LOOP" = 1 ] && [ "$FZX_PRINT" = 1 ] || false
  _launch FZX_PRINT=1
  [ "${FZX_LOOP:-0}" != 1 ]
  # the loop key turned it off since: a relaunch of the tree keeps it off
  fzx::_kv_set "$FZX_SESSION_DIR/state/output_loop" 0
  fzx::session_create counter "$COUNTER_DIR"
  _FZX_ROOT_SESSION="$FZX_SESSION"
  fzx::_kv_set "$FZX_SESSION_DIR/state/output_auto" 1
  fzx::_kv_set "$FZX_SESSION_DIR/state/output_loop" 0
  unset FZX_LOOP FZX_PRINT FZX_OUTPUT_PANE
  fzx::output_binds counter 0
  [ "${FZX_LOOP:-0}" = 0 ]
}

@test "claude pane: todos launched in tmux sends its picks there; --paste keeps its pane; the user's settings turn it off" {
  claude_tmux
  printf '%s\t%s\t%s\t%s\n' %1 zsh "$PWD" /dev/pts/1 %2 claude "$PWD" /dev/pts/2 > "$BATS_TEST_TMPDIR/cpanes"
  "$FZX" -m todos > /dev/null
  [ "$(fzf_binds enter | tail -1)" = "enter:transform($FZX _cb output loop action send {+1} {+3})" ]
  printf '%s\t%s\t%s\t%s\n' %1 zsh "$PWD" /dev/pts/1 %2 claude "$PWD" /dev/pts/2 %3 zsh "$PWD" /dev/pts/3 > "$BATS_TEST_TMPDIR/cpanes"
  "$FZX" -m todos --paste %3 > /dev/null
  [ "$(fzf_binds enter | tail -1)" = "enter:transform($FZX _cb output loop action send {+1} {+3})" ]
  # --paste's target: no Claude pane looked for on that launch (one log line, the first launch's)
  [ "$(grep -c 'Claude Code pane' "$LOG")" -eq 1 ]
  # the user's FZX_OUTPUT_CLAUDE=0: no Claude pane looked for, but the list still loops (enter prints);
  # FZX_OUTPUT_LOOP=0 as well makes it a plain list
  mkdir -p "$FZX_CONFIG_DIR/modules/todos"
  echo 'FZX_OUTPUT_CLAUDE=0' > "$FZX_CONFIG_DIR/modules/todos/config.sh"
  "$FZX" -m todos > /dev/null
  [ "$(grep -c 'Claude Code pane' "$LOG")" -eq 1 ]
  [[ "$(fzf_binds enter | tail -1)" == *"_cb output loop"* ]]
  printf 'FZX_OUTPUT_CLAUDE=0\nFZX_OUTPUT_LOOP=0\n' > "$FZX_CONFIG_DIR/modules/todos/config.sh"
  "$FZX" -m todos > /dev/null
  [[ "$(fzf_binds enter | tail -1)" != *"_cb output"* ]]
}

@test "callback: loop pastes, notes it in the footer, clears the selection and reloads" {
  load_libs log session
  fzx::session_create counter "$COUNTER_DIR"
  FZX_OUTPUT_PANE=%2 run "$FZX" _cb output loop items 0 3 -- a b
  [ "$status" -eq 0 ]
  [[ "$output" == "change-footer"*"sent to %2 (2)"*"+clear-selection+reload($FZX _cb source)" ]]
  [ "$(sed -n '3,4p' "$CALLS")" = $'a\nb' ]
  # a pane gone: the footer says so, the selection stays, and the target is dropped: the info line loses
  # its mark and enter prints from now on
  FZX_OUTPUT_PANE=%9 run "$FZX" _cb output loop items 0 -- a
  [[ "$output" == "change-footer"*"pane %9 is gone: enter prints now (alt-G picks another)"* ]]
  [[ "$output" != *clear-selection* ]]
  [ -f "$FZX_SESSION_DIR/state/output_pane" ] && [ -z "$(< "$FZX_SESSION_DIR/state/output_pane")" ] || false
  [[ "$output" == *"+change-info-command()" && "$output" != *toggle* ]]
  FZX_OUTPUT_PANE=%9 run "$FZX" _cb output loop items 0 -- b
  [[ "$output" == *"printed"* ]]
  [ "$(< "$FZX_SESSION_DIR/out")" = b ]
}

@test "callback: check drops only a pane tmux cannot find (and unbinds itself), logged at debug" {
  load_libs log session
  fzx::session_create counter "$COUNTER_DIR"
  FZX_LOG_LEVEL=info FZX_OUTPUT_PANE=%2 run "$FZX" _cb output check
  [ "$status" -eq 0 ] && [ -z "$output" ] || false
  ! grep -q 'cb output check' "$LOG" || false
  # a server that does not answer is not a pane gone
  STUB_TMUX_DOWN=1 FZX_OUTPUT_PANE=%9 run "$FZX" _cb output check
  [ -z "$output" ]
  [ ! -e "$FZX_SESSION_DIR/state/output_pane" ]
  FZX_OUTPUT_PANE=%9 run "$FZX" _cb output check
  [[ "$output" == "change-footer"*"pane %9 is gone"*"+unbind(focus)+change-info-command()" ]]
  [ -z "$(< "$FZX_SESSION_DIR/state/output_pane")" ]
  grep -q 'cb output check' "$LOG"
}

@test "callback: target picks a pane (and binds the check), says so on a tmux without display-panes -P" {
  load_libs log session
  fzx::session_create counter "$COUNTER_DIR"
  STUB_TMUX_PICK=%2 run "$FZX" _cb output target
  # the info line gets the new target's mark, written into the command
  [[ "$output" == "change-footer"*"enter sends to %2"*"+rebind(focus)+change-info-command(printf %s \"\$FZF_INFO\"'  "*"%2"*"')" ]]
  [ "$(< "$FZX_SESSION_DIR/state/output_pane")" = %2 ]
  # escape picks nothing: no action
  run "$FZX" _cb output target
  [ "$status" -eq 0 ] && [ -z "$output" ] || false
  STUB_TMUX_OLD=1 STUB_TMUX_PICK=%3 run "$FZX" _cb output target
  [[ "$output" == "change-footer"*"picking a pane needs tmux 3.9"* ]]
  [ "$(< "$FZX_SESSION_DIR/state/output_pane")" = %2 ]
  # the old tmux was not asked to show the pane numbers
  [ "$(grep -c '^display-panes' "$CALLS")" -eq 2 ]
}

@test "callback: target refuses fzx's own pane inline (not in a popup or split), anything not a pane id, no tmux" {
  load_libs log session
  fzx::session_create counter "$COUNTER_DIR"
  # inline: the paste would land in fzf
  STUB_TMUX_PICK=%1 run "$FZX" _cb output target
  [[ "$output" == "change-footer"*"%1 is the pane fzf runs in"* && "$output" != *change-info-command* ]]
  [ ! -e "$FZX_SESSION_DIR/state/output_pane" ]
  STUB_TMUX_PICK=nope run "$FZX" _cb output target
  [[ "$output" == "change-footer"*"nope is the pane fzf runs in"* ]]
  # placed elsewhere (a popup, a split), fzx's own pane is the one it was started from
  fzx::_kv_set "$FZX_SESSION_DIR/state/placement" popup
  STUB_TMUX_PICK=%1 run "$FZX" _cb output target
  [[ "$output" == "change-footer"*"enter sends to %1"* ]]
  [ "$(< "$FZX_SESSION_DIR/state/output_pane")" = %1 ]
  # no tmux: said so, nothing asked of tmux
  : > "$CALLS"
  TMUX="" STUB_TMUX_PICK=%2 run "$FZX" _cb output target
  [[ "$output" == "change-footer"*"a target pane needs tmux"* ]]
  [ ! -s "$CALLS" ] && [ "$(< "$FZX_SESSION_DIR/state/output_pane")" = %1 ] || false
}

@test "callback: loop-toggle turns the loop on and off for the tree: its state, the title's mark, the border label" {
  load_libs log session
  fzx::session_create counter "$COUNTER_DIR"
  export FZX_ICONS=none NO_COLOR=1
  run "$FZX" _cb output loop-toggle
  [ "$status" -eq 0 ]
  [ "$(< "$FZX_SESSION_DIR/state/output_loop")" = 1 ]
  [ "$(< "$FZX_SESSION_DIR/meta/title_marks")" = " loop" ]
  [[ "$output" == "change-border-label( counter loop )+change-footer"*"loop on: enter sends and stays open"* ]]
  # off again: read from the root's state, not the launch's environment
  FZX_LOOP=1 run "$FZX" _cb output loop-toggle
  [ "$(< "$FZX_SESSION_DIR/state/output_loop")" = 0 ]
  [ -z "$(< "$FZX_SESSION_DIR/meta/title_marks")" ]
  [[ "$output" == "change-border-label( counter )+change-footer"*"loop off: enter sends and closes"* ]]
  run "$FZX" _cb output loop-toggle
  [ "$(< "$FZX_SESSION_DIR/state/output_loop")" = 1 ]
}

@test "state: a child screen starts with the tree's target and loop as the keys left them, over its environment" {
  load_libs log session opts output components actions
  export FZX_ICONS=none NO_COLOR=1
  fzx::session_create counter "$COUNTER_DIR"
  fzx::_kv_set "$FZX_SESSION_DIR/state/output_pane" %3
  fzx::_kv_set "$FZX_SESSION_DIR/state/output_loop" 1
  fzx::session_create_child counter "$COUNTER_DIR"
  FZX_OUTPUT_PANE=%2 FZX_LOOP=0
  fzx::output_state
  [ "$FZX_OUTPUT_PANE" = %3 ] && [ "$FZX_LOOP" = 1 ] || false
  # what a launch of the child binds: the loop's enter, the check, the mark of %3
  FZX_OUTPUT_PANE=%2 FZX_LOOP=0 FZX_OPTS=()
  fzx::output_binds counter 0
  printf '%s\n' "${FZX_OPTS[@]}" | grep -q -- "^enter:transform(.*_cb output loop items "
  printf '%s\n' "${FZX_OPTS[@]}" | grep -qx -- "--info-command=printf %s \"\$FZF_INFO\"'  to %3'"
  [ "$(< "$FZX_SESSION_DIR/meta/title_marks")" = " loop" ]
  # a target dropped since (empty state): no mark, the check unbound at start
  local d
  fzx::_output_root_dir d
  fzx::_kv_set "$d/state/output_pane" ""
  FZX_OPTS=()
  fzx::output_binds counter 0
  ! printf '%s\n' "${FZX_OPTS[@]}" | grep -q -- '--info-command' || false
  printf '%s\n' "${FZX_OPTS[@]}" | grep -qx -- 'start:+unbind(focus)'
}

@test "owner: after the target is found gone, what enter sends is printed once fzf closes" {
  # the second send finds %2 gone: dropped, and the third goes to the out file
  export STUB_FZF_RUN="'$FZX' _cb output loop items 0 -- first > /dev/null; sed -i '/^%2 /d' '$BATS_TEST_TMPDIR/panes'; '$FZX' _cb output loop items 0 -- second > /dev/null; '$FZX' _cb output loop items 0 -- third > /dev/null"
  run --separate-stderr "$FZX" -m counter --loop --to %2
  [ "$status" -eq 0 ]
  [ "$output" = third ]
  grep -q '^first$' "$CALLS" && ! grep -q '^second$\|^third$' "$CALLS" || false
}

@test "callback: without a pane the lines go to the root's out file; once prints nothing" {
  load_libs log session
  fzx::session_create counter "$COUNTER_DIR"
  run "$FZX" _cb output loop items 0 -- one
  [[ "$output" == *"printed"* ]]
  run "$FZX" _cb output once items 0 -- two
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ "$(< "$FZX_SESSION_DIR/out")" = $'one\ntwo' ]
}

@test "owner: --loop output is streamed to a pipe, then the rest once fzf closes" {
  export STUB_FZF_RUN="'$FZX' _cb output loop items 0 -- first > /dev/null; sleep 0.3; '$FZX' _cb output loop items 0 1 -- second third > /dev/null"
  run --separate-stderr "$FZX" -m counter --loop
  [ "$status" -eq 0 ]
  [ "$output" = $'first\nsecond\nthird' ]
}

@test "title and info: the loop icon in the title, the target icon and pane after fzf's info" {
  # the stub answers #{pane_current_command} with zsh for a pane it knows
  sed -i 's/^    awk -v t="\$t"/    [[ "${5:-}" == "#{pane_id} #{pane_current_command}" ]] \&\& { awk -v t="$t" '"'"'$1 == t { print $1 " zsh"; f = 1 } END { exit !f }'"'"' "$panes"; exit; }\n    awk -v t="$t"/' "$BATS_TEST_TMPDIR/bin/tmux"
  export FZX_TITLE_CURRENT_COLOR="" FZX_ICONS=unicode NO_COLOR=1
  "$FZX" -m counter --loop --to right > /dev/null
  read_fzf_args
  run grep '^--border-label=' < <(printf '%s\n' "${FZF_ARGS[@]}")
  [ "$output" = "--border-label= counter:one ∞ " ]
  run grep '^--info-command=' < <(printf '%s\n' "${FZF_ARGS[@]}")
  [[ "$output" == "--info-command=printf %s \"\$FZF_INFO\"'  ▸ %"[0-9]*"'" ]]
  # the command, as fzf runs it (sh -c), with the mark written in; a quote in it stays one
  local p="${output##*▸ }"
  [ "$(FZF_INFO='2/2 (0)' sh -c "${output#--info-command=}")" = "2/2 (0)  ▸ ${p%\'}" ]
  libs
  local c
  FZX_ICONS=none FZX_OUTPUT_PANE="%2'x" fzx::_output_info_cmd c
  [ "$(FZF_INFO='2/2 (0)' sh -c "$c")" = "2/2 (0)  to %2'x (gone)" ]
  # an in-place refresh (lib/nav.sh) makes the title again from the session: the mark comes with it
  libs
  local m
  fzx::session_create counter "$COUNTER_DIR"
  fzx::meta_set title_marks " ∞"
  fzx::session_title m
  [ "$m" = "counter ∞" ]
  # words without icons; a pane that is gone says so
  FZX_ICONS=none FZX_LOOP=1 fzx::output_title m
  [ "$m" = " loop" ]
  FZX_ICONS=none FZX_OUTPUT_PANE=%2 fzx::output_target m
  [ "$m" = "to %2" ]
  FZX_OUTPUT_PANE=%9 fzx::output_target m
  [ "$m" = "▸ %9 (gone)" ]
  # colored: the icon in output_target, the pane in output_pane, each on its own
  declare -A FZX_COLORS=([output_target]="1;31" [output_pane]="2")
  NO_COLOR="" FZX_ICONS=none FZX_OUTPUT_PANE=%2 fzx::output_target m
  [ "$m" = $'\e[1;31mto\e[0m \e[2m%2\e[0m' ]
  # no flags: no marks, no info command
  "$FZX" -m counter > /dev/null
  read_fzf_args
  printf '%s\n' "${FZF_ARGS[@]}" | grep -qx -- '--border-label= counter:one '
  ! printf '%s\n' "${FZF_ARGS[@]}" | grep -q -- '--info-command' || false
}

@test "binds: a module whose own enter asks (FZX_OUTPUT_ENTER_ASKS) keeps it, and gets the sending action in meta" {
  "$FZX" gc --all > /dev/null
  COUNTER_BIND_ENTER=1 COUNTER_ENTER_ASKS=1 "$FZX" --keep -m counter --to right --loop > /dev/null
  [ "$(fzf_binds enter | tail -1)" = "enter:accept" ]
  ! fzf_binds start | grep -q 'binds enter' || false
  local d
  d="$(session_dirs | head -1)"
  [ "$(< "$d/meta/output_enter")" = "transform($FZX _cb output loop items {+n} -- {+})" ]
  # without --to or --loop there is nothing to send: the meta is empty, the module's enter accepts
  "$FZX" gc --all > /dev/null
  COUNTER_BIND_ENTER=1 COUNTER_ENTER_ASKS=1 "$FZX" --keep -m counter > /dev/null
  d="$(session_dirs | head -1)"
  [ ! -s "$d/meta/output_enter" ]
}

@test "glyphs: enter on a glyph answers with the sending action when the screen has one; in blocks it opens the block" {
  load_libs log session
  fzx::session_create glyphs "$FZX_REPO/modules/glyphs"
  fzx::state_set mode nerd
  run "$FZX" _cb transform enter name group
  [ "$output" = accept ]
  fzx::meta_set output_enter 'transform(send)'
  run "$FZX" _cb transform enter name group
  [ "$output" = 'transform(send)' ]
  fzx::state_set mode blocks
  run "$FZX" _cb transform enter 'Arrows' group
  [ "$output" != 'transform(send)' ]
}
