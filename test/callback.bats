#!/usr/bin/env bats
# `fzx _cb <verb>`: the handlers fzf binds invoke

load test_helper

COUNTER_DIR="$(readlink -f "$BATS_TEST_DIRNAME/fixtures/modules/counter")"

setup() {
  setup_fzx
  load_libs log session
  fzx::session_create counter "$COUNTER_DIR"
}

# record modes as a launch would
set_modes() {
  printf '%s\0' "$@" > "$FZX_SESSION_DIR/meta/modes"
}

@test "load: runs the source when there is no cache and writes the cache" {
  run "$FZX" _cb load
  [ "$status" -eq 0 ]
  [ "$output" = $'main:item-1-a\nmain:item-1-b' ]
  [ "$(< "$FZX_SESSION_DIR/data/main")" = "$output" ]
}

@test "load: serves the cache without rerunning the source" {
  "$FZX" _cb load > /dev/null
  run "$FZX" _cb load
  [ "$output" = $'main:item-1-a\nmain:item-1-b' ]
  [ "$(< "$COUNTER_FILE")" = 1 ]
  grep -q 'load: cache hit' "$LOG"
}

@test "load: the source sees the current mode and each mode has its own cache" {
  set_modes one two
  run "$FZX" _cb load
  [ "$output" = $'one:item-1-a\none:item-1-b' ]
  fzx::state_set mode two
  run "$FZX" _cb load
  [ "$output" = $'two:item-2-a\ntwo:item-2-b' ]
  fzx::state_set mode one
  run "$FZX" _cb load
  [ "$output" = $'one:item-1-a\none:item-1-b' ]
  [ -f "$FZX_SESSION_DIR/data/one" ] && [ -f "$FZX_SESSION_DIR/data/two" ] || false
}

@test "source: always reruns the source and replaces the cache" {
  "$FZX" _cb load > /dev/null
  run "$FZX" _cb source
  [ "$output" = $'main:item-2-a\nmain:item-2-b' ]
  [ "$(< "$FZX_SESSION_DIR/data/main")" = "$output" ]
}

@test "source: passes the session's module args" {
  fzx::session_destroy
  fzx::session_create counter "$COUNTER_DIR" --all "x y"
  run "$FZX" _cb source
  [ "${lines[2]}" = "args:--all x y" ]
}

@test "source: a failing source keeps the previous cache" {
  "$FZX" _cb load > /dev/null
  COUNTER_FAIL=1 run "$FZX" _cb source
  [ "$status" -eq 3 ]
  [ "$(< "$FZX_SESSION_DIR/data/main")" = $'main:item-1-a\nmain:item-1-b' ]
  [ -z "$(find "$FZX_SESSION_DIR/data" -name 'main.*')" ]
  grep -q 'source failed mode=main rc=3, cache kept' "$LOG"
}

@test "source: one that fails says why in the footer (its first stderr line, else its status), posted to fzf" {
  python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$FZX_SESSION_DIR/fzf.sock"
  mkdir -p "$BATS_TEST_TMPDIR/b"
  printf '#!/bin/sh\nwhile [ $# -gt 1 ]; do shift; done\nprintf "%%s\\n" "$1" >> "%s"\n' "$BATS_TEST_TMPDIR/posted" \
    > "$BATS_TEST_TMPDIR/b/curl"
  chmod +x "$BATS_TEST_TMPDIR/b/curl"
  export PATH="$BATS_TEST_TMPDIR/b:$PATH"
  posted() {
    local i
    for ((i = 0; i < 100; i++)); do [[ -s "$BATS_TEST_TMPDIR/posted" ]] && break; sleep 0.05; done
    cat "$BATS_TEST_TMPDIR/posted" 2> /dev/null
    rm -f "$BATS_TEST_TMPDIR/posted"
  }
  "$FZX" _cb load > /dev/null
  COUNTER_QUIET=1 COUNTER_FAIL=1 COUNTER_FAIL_MSG="counter: no server at :9091" run "$FZX" _cb source
  [ "$status" -eq 3 ]
  [[ "$(posted)" == "change-footer("*"✗ main: counter: no server at :9091"*")+bg-transform(sleep 8; "* ]]
  COUNTER_QUIET=1 COUNTER_FAIL=1 run "$FZX" _cb source
  [[ "$(posted)" == *"✗ main: the list failed (exit 3)"* ]]
  # success posts nothing, and leaves no file: a failure after it posts, and its post is the only one
  run "$FZX" _cb source
  [ "$status" -eq 0 ]
  [ -z "$(find "$FZX_SESSION_DIR" -maxdepth 1 -name 'source_err.*')" ]
  COUNTER_QUIET=1 COUNTER_FAIL=1 run "$FZX" _cb source
  run posted
  [ "${#lines[@]}" -eq 1 ]
  [[ "$output" == *"the list failed (exit 3)"* ]]
}

@test "action: a failure on the terminal waits for a key before fzf comes back, once, also when the action paused" {
  pty() { printf 'xy' | timeout 10 script -qec "$FZX _cb action $1 item" /dev/null; }
  run pty fail
  [ "$(grep -o 'failed (exit 1)' <<< "$output" | wc -l)" -eq 1 ]
  run pty selfpause
  [ "$(grep -o 'press a key' <<< "$output" | wc -l)" -eq 1 ]
  [[ "$output" == *"failed (exit 2)"* ]]
  [ -z "$(find "$FZX_SESSION_DIR" -maxdepth 1 -name 'paused.*')" ]
  # off a terminal: no question (fzf has the keyboard)
  run "$FZX" _cb action fail item
  [ "$status" -eq 1 ] && [[ "$output" != *"press a key"* ]] || false
}

@test "source: stderr goes to the log, not to fzf" {
  run --separate-stderr "$FZX" _cb source
  [[ "$output" != *stderr* ]]
  [ -z "$stderr" ]
  grep -q 'counter stderr run 1' "$LOG"
}

@test "preview: calls <module>::preview with the args" {
  run "$FZX" _cb preview item-1-a "x y"
  [ "$status" -eq 0 ]
  [ "$output" = "preview:item-1-a x y" ]
}

@test "action: calls <module>::action, logs stderr and passes the exit code" {
  run "$FZX" _cb action mark a b
  [ "$status" -eq 0 ]
  [ "$(< "$COUNTER_FILE.actions")" = "mark a b" ]
  grep -q 'action stderr' "$LOG"
  run "$FZX" _cb action fail a
  [ "$status" -eq 1 ]
}

@test "callbacks are logged with verb, rc and duration" {
  "$FZX" _cb source > /dev/null
  run grep -E "$FZX_SESSION +[0-9]+ +info +cb source rc=0 [0-9]+ms" "$LOG"
  [ "$status" -eq 0 ]
}

@test "unknown verb fails with 2" {
  run "$FZX" _cb bogus
  [ "$status" -eq 2 ]
  [[ "$output" == *"unknown callback verb: bogus"* ]]
}

@test "outside a session fails with 2" {
  FZX_SESSION=nope run "$FZX" _cb load
  [ "$status" -eq 2 ]
  [[ "$output" == *"outside a session"* ]]
}

@test "missing module function fails with 127" {
  local mod="$BATS_TEST_TMPDIR/mods/bare"
  mkdir -p "$mod"
  fzx::meta_set module bare
  fzx::meta_set module_dir "$mod"
  run -127 "$FZX" _cb preview x
  [[ "$output" == *"bare::preview not defined"* ]]
}

@test "mode next/prev: cycles with wrap-around, updates state, reloads in place" {
  set_modes one two
  fzx::state_set mode one
  run "$FZX" _cb mode next
  [ "$status" -eq 0 ]
  [ "$(< "$FZX_SESSION_DIR/state/mode")" = two ]
  [[ "$output" == "change-border-label( counter:two )+change-footer("*")+reload($FZX _cb load)" ]]
  run "$FZX" _cb mode next
  [ "$(< "$FZX_SESSION_DIR/state/mode")" = one ]
  run "$FZX" _cb mode prev
  [ "$(< "$FZX_SESSION_DIR/state/mode")" = two ]
}

@test "mode: footer highlights the new mode" {
  set_modes one two
  run "$FZX" _cb mode two
  local on=$'\e[38;5;45;1m' off=$'\e[38;5;240m' rst=$'\e[0m'
  [[ "$output" == *"change-footer(${off}one${rst}  ${on}two${rst})"* ]]
}

@test "mode: a named mode is selected; an unknown one fails with 2 and changes nothing" {
  set_modes one two
  run "$FZX" _cb mode two
  [ "$(< "$FZX_SESSION_DIR/state/mode")" = two ]
  run "$FZX" _cb mode nine
  [ "$status" -eq 2 ]
  [ "$(< "$FZX_SESSION_DIR/state/mode")" = two ]
}

@test "mode: a single mode prints nothing" {
  run "$FZX" _cb mode next
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "mode: mode_restart restarts fzf into the new mode, keeping the query" {
  set_modes one two three
  fzx::state_set mode two
  FZF_QUERY="abc" FZF_POS=7 run "$FZX" _cb mode next
  [ "$output" = "become:$FZX --resume $FZX_SESSION -m :three" ]
  [ "$(< "$FZX_SESSION_DIR/state/mode")" = two ]
  [ "$(< "$FZX_SESSION_DIR/state/query")" = abc ]
  [ "$(< "$FZX_SESSION_DIR/state/pos")" = 1 ]
}

@test "nav resume: saves query and position, becomes the same session" {
  FZF_QUERY="foo bar" FZF_POS=4 run "$FZX" _cb nav resume
  [ "$status" -eq 0 ]
  [ "$output" = "become:$FZX --resume $FZX_SESSION" ]
  [ "$(< "$FZX_SESSION_DIR/state/query")" = "foo bar" ]
  [ "$(< "$FZX_SESSION_DIR/state/pos")" = 4 ]
}

@test "nav back: rings the bell at the root" {
  run "$FZX" _cb nav back
  [ "$status" -eq 0 ]
  [ "$output" = bell ]
}

@test "nav escape: aborts at the root and returns to the immediate parent from descendants" {
  local root="$FZX_SESSION" child grandchild
  run "$FZX" _cb nav escape
  [ "$status" -eq 0 ]
  [ "$output" = abort ]
  run "$FZX" _cb nav goto counter --child
  child="${output##* }"
  FZX_SESSION="$child" run "$FZX" _cb nav goto counter --grandchild
  grandchild="${output##* }"
  FZF_QUERY='saved child query' FZF_POS=3 FZX_SESSION="$grandchild" run "$FZX" _cb nav escape
  [ "$status" -eq 0 ]
  [ "$output" = "become:$FZX --resume $child" ]
  [ "$(cat "$FZX_RUNTIME_DIR/sessions/$grandchild/state/query")" = 'saved child query' ]
  [ "$(cat "$FZX_RUNTIME_DIR/sessions/$grandchild/state/pos")" = 3 ]
  FZX_SESSION="$child" run "$FZX" _cb nav escape
  [ "$status" -eq 0 ]
  [ "$output" = "become:$FZX --resume $root" ]
}

@test "nav goto: creates a child linked to its parent and the root" {
  local parent="$FZX_SESSION" owner
  owner="$(< "$FZX_SESSION_DIR/meta/owner_pid")"
  run "$FZX" _cb nav goto counter --x 1
  [ "$status" -eq 0 ]
  [[ "$output" == "become:$FZX --resume "* ]]
  local child="${output##* }"
  [ "$child" != "$parent" ]
  local cdir="$FZX_RUNTIME_DIR/sessions/$child"
  [ "$(< "$cdir/meta/parent")" = "$parent" ]
  [ "$(< "$cdir/meta/root")" = "$parent" ]
  [ "$(< "$cdir/meta/owner_pid")" = "$owner" ]
  mapfile -d '' -t args < "$cdir/meta/args"
  [ "${args[*]}" = "--x 1" ]
}

@test "nav goto: the same target and args reuse the child; other args make a new one" {
  run "$FZX" _cb nav goto counter --x 1
  local first="${output##* }"
  run "$FZX" _cb nav goto counter --x 1
  [ "${output##* }" = "$first" ]
  run "$FZX" _cb nav goto counter --x 2
  [ "${output##* }" != "$first" ]
}

@test "nav goto: module:mode passes the mode to the resumed session" {
  run "$FZX" _cb nav goto counter:two
  [[ "$output" == "become:$FZX --resume "*" -m :two" ]]
}

@test "nav goto: a hidden mode has a session of its own, apart from the module's" {
  local plain hidden
  run "$FZX" _cb nav goto git
  [ "$status" -eq 0 ]
  plain="${output##*--resume }" plain="${plain%% *}"
  run "$FZX" _cb nav goto git:templates
  [ "$status" -eq 0 ]
  hidden="${output##*--resume }" hidden="${hidden%% *}"
  [ -n "$plain" ] && [ "$plain" != "$hidden" ] || false
  # a mode that is not hidden is a view of the module's
  run "$FZX" _cb nav goto git:log
  [[ "$output" == *"--resume $plain "* ]]
  run "$FZX" _cb nav goto git:templates
  [[ "$output" == *"--resume $hidden "* ]]
}

@test "nav goto: an unknown module fails with 2 and creates nothing" {
  run "$FZX" _cb nav goto nope
  [ "$status" -eq 2 ]
  [ "$(session_dirs | wc -l)" -eq 1 ]
}

@test "nav back: from a child becomes the parent; grandchildren keep the root" {
  local root="$FZX_SESSION"
  run "$FZX" _cb nav goto counter --x 1
  local child="${output##* }"
  FZX_SESSION="$child" run "$FZX" _cb nav goto counter --y 1
  local grandchild="${output##* }"
  [ "$(< "$FZX_RUNTIME_DIR/sessions/$grandchild/meta/root")" = "$root" ]
  FZX_SESSION="$grandchild" run "$FZX" _cb nav back
  [ "$output" = "become:$FZX --resume $child" ]
}

@test "nav: unknown action fails with 2" {
  run "$FZX" _cb nav sideways
  [ "$status" -eq 2 ]
}

@test "action: its errors go to the terminal when it has one, else to the log" {
  command -v script > /dev/null || skip "script(1) is not installed"
  mkdir -p "$BATS_TEST_TMPDIR/m"
  printf 'errs::action() { printf "to-stderr\\n" >&2; }\n' > "$BATS_TEST_TMPDIR/m/actions.sh"
  touch "$BATS_TEST_TMPDIR/m/config.sh"
  printf errs > "$FZX_SESSION_DIR/meta/module"
  printf %s "$BATS_TEST_TMPDIR/m" > "$FZX_SESSION_DIR/meta/module_dir"
  run "$FZX" _cb action x a
  grep -q to-stderr "$FZX_STATE_DIR/fzx.log"
  run timeout 10 script -qec "'$FZX' _cb action x a" /dev/null
  [[ "$output" == *to-stderr* ]]
  [ "$(grep -c to-stderr "$FZX_STATE_DIR/fzx.log")" -eq 1 ]
}

@test "source: a writer that fails (a full disk) keeps the old cache; a flood of errors is cut short in the log" {
  mkdir -p "$BATS_TEST_TMPDIR/m" "$BATS_TEST_TMPDIR/b" "$FZX_CONFIG_DIR"
  printf 'errs::source() { seq 1 50000 >&2; echo row; }\n' > "$BATS_TEST_TMPDIR/m/source.sh"
  touch "$BATS_TEST_TMPDIR/m/config.sh"
  printf errs > "$FZX_SESSION_DIR/meta/module"
  printf %s "$BATS_TEST_TMPDIR/m" > "$FZX_SESSION_DIR/meta/module_dir"
  echo FZX_LOG_STDERR_KB=4 > "$FZX_CONFIG_DIR/config.sh"
  run "$FZX" _cb source reload
  [ "$status" -eq 0 ]
  local i
  for ((i = 0; i < 50; i++)); do grep -q 'more lines left out' "$FZX_STATE_DIR/fzx.log" && break; sleep 0.1; done
  grep -q 'stderr of errs' "$FZX_STATE_DIR/fzx.log"
  grep -q 'more lines left out' "$FZX_STATE_DIR/fzx.log"
  [ "$(wc -c < "$FZX_STATE_DIR/fzx.log")" -lt 20000 ]
  printf '#!/bin/sh\ncat > /dev/null\nexit 1\n' > "$BATS_TEST_TMPDIR/b/tee"
  cp "$BATS_TEST_TMPDIR/b/tee" "$BATS_TEST_TMPDIR/b/gnutee"
  chmod +x "$BATS_TEST_TMPDIR/b/tee" "$BATS_TEST_TMPDIR/b/gnutee"
  PATH="$BATS_TEST_TMPDIR/b:$PATH" run "$FZX" _cb source reload
  [ "$status" -ne 0 ]
  grep -q 'source failed' "$FZX_STATE_DIR/fzx.log"
}

@test "borderless (FZX_BORDERLESS=1): the preview a column in from each side, the width it is given two less" {
  export COUNTER_COLOR=1
  FZX_BORDERLESS=1 run "$FZX" _cb preview x
  [ "$output" = $' \e[33mpreview:x\e[0m' ]
  FZX_BORDERLESS=1 NO_COLOR=1 run "$FZX" _cb preview x
  [ "$output" = " preview:x" ]
  run "$FZX" _cb preview x
  [ "$output" = $'\e[33mpreview:x\e[0m' ]
}

@test "NO_COLOR: the rows and the preview of a module that colors anyway are plain; without it the colors stay" {
  export COUNTER_COLOR=1
  run "$FZX" _cb source
  [[ "$output" == *$'\e[32m'* ]]
  NO_COLOR=1 run "$FZX" _cb source
  [ "$output" = $'main:item-2-a\nmain:item-2-b' ]
  run "$FZX" _cb preview x
  [ "$output" = $'\e[33mpreview:x\e[0m' ]
  NO_COLOR=1 run "$FZX" _cb preview x
  [ "$output" = "preview:x" ]
  # fzx rows, as fzf-tab lists
  mkdir -p "$FZX_CONFIG_DIR/modules/counter"
  echo 'FZX_WORD_NTH=1' > "$FZX_CONFIG_DIR/modules/counter/config.sh"
  NO_COLOR=1 run "$FZX" rows counter
  [[ "$output" != *$'\e['* && "$output" == *"item-"* ]]
}

@test "source: the files of searches and reloads fzf killed (their process gone) are removed, a running one's kept" {
  local dead
  true & dead=$!
  wait "$dead"
  mkdir -p "$FZX_SESSION_DIR/data"
  for f in count source_err data/main; do
    : > "$FZX_SESSION_DIR/$f.$dead"
    : > "$FZX_SESSION_DIR/$f.$$"
  done
  run "$FZX" _cb source
  [ "$status" -eq 0 ]
  for f in count source_err data/main; do
    [ ! -e "$FZX_SESSION_DIR/$f.$dead" ]
    [ -e "$FZX_SESSION_DIR/$f.$$" ]
  done
}

@test "a tee that aborts (uutils' under load) takes no list with it where GNU's is installed; none is called by its name" {
  load_libs log session
  local real
  real="$(command -v gnutee || command -v tee)"
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/bin/sh\necho panicked >&2\nexit 134\n' > "$BATS_TEST_TMPDIR/bin/tee"
  printf '#!/bin/sh\nexec %s "$@"\n' "$real" > "$BATS_TEST_TMPDIR/bin/gnutee"
  chmod +x "$BATS_TEST_TMPDIR/bin/tee" "$BATS_TEST_TMPDIR/bin/gnutee"
  fzx::session_create ps "$FZX_REPO/modules/ps"
  printf '%s\0' user all tree > "$FZX_SESSION_DIR/meta/modes"
  PATH="$BATS_TEST_TMPDIR/bin:$PATH" run "$FZX" _cb load
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" =~ ^\ *PID ]]
  run grep -rnE '(^|[|;&(] *)(command )?tee ' "$FZX_REPO/lib" "$FZX_REPO/modules" --include='*.sh'
  # comments, and the one in fzx::tee
  [ "$(grep -vE ':[0-9]+: *#|command gnutee' <<< "$output")" = "" ]
}
