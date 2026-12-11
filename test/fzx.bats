#!/usr/bin/env bats
# bin/fzx: argument handling, session ownership, resume and dry-run, against a stub fzf

load test_helper

setup() {
  setup_fzx
  stub_fzf
}

@test "--help prints usage" {
  run "$FZX" --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"usage: fzx"* ]]
}

@test "--help: piped it is plain, every entry on one line, each section's descriptions in one column" {
  run env -u COLUMNS "$FZX" --help
  [[ "$output" != *$'\e'* ]]
  [[ "$output" == *'Run'*'Commands'*'Options'* ]]
  run bash -c "env -u COLUMNS '$FZX' --help | grep -c '^ \{10,\}'"
  [ "$output" = 0 ]
  # for each section, how many different columns its descriptions start in
  run bash -c "env -u COLUMNS '$FZX' --help | awk '/^[A-Z]/ { s = \$0; next } /^  / { match(\$0, /[^ ]  +[^ ]/); c[s \" \" RSTART + RLENGTH] = 1 } END { for (k in c) { split(k, p, \" \"); n[p[1]]++ } for (k in n) print k, n[k] }' | sort | paste -sd ,"
  [ "$output" = "Commands 1,Options 1,Run 1" ]
  local key
  for key in gc stats config jump keys builtin preview 'debug tail' 'debug send' completion '--popup' '--float' '--split' '--keep' '--version' FZX_MODULE_PATH; do
    "$FZX" --help | grep -qF -- "$key"
  done
}

@test "--help: fitted to COLUMNS, nothing past it, descriptions never in the first column" {
  local w
  for w in 60 80 120; do
    run bash -c "COLUMNS=$w '$FZX' --help | awk -v w=$w 'length(\$0) > w' | wc -l"
    [ "$output" = 0 ]
    # in a section, every line that is not an entry starts where that section's descriptions do
    run bash -c "COLUMNS=$w '$FZX' --help | awk '
      /^[A-Z]/ { col = 0; next }
      /^  (fzx|-|    -)/ { if (match(\$0, /[^ ]  +[^ ]/)) { c = RSTART + RLENGTH - 1; if (col && c != col) print \"entry\", \$0; col = c } next }
      /^ / { match(\$0, /[^ ]/); if (col && RSTART != col) print \"wrapped\", \$0; if (!col) col = RSTART }'"
    [ -z "$output" ]
  done
  # wide enough: as piped
  run bash -c "diff <(COLUMNS=300 '$FZX' --help) <(env -u COLUMNS '$FZX' --help)"
  [ "$status" -eq 0 ]
  # too wide for the column: the entry alone, its description below
  run bash -c "COLUMNS=80 '$FZX' --help | grep -A1 -F 'fzx stats'"
  [[ "${lines[0]}" == *'[--raw]' && "${lines[1]}" == *'usage statistics' ]]
}

@test "--help on a real terminal: its width is found without COLUMNS, and descriptions wrap in their column" {
  command -v script > /dev/null || skip "no script command"
  run script -qec "stty cols 70; env -u COLUMNS NO_COLOR=1 '$FZX' --help" /dev/null < /dev/null
  [ "$status" -eq 0 ]
  local plain long=0 wrapped=0 line
  plain="${output//$'\r'/}"
  while IFS= read -r line; do
    ((${#line} <= 70)) || long=$((long + 1))
    [[ "$line" == "        "* ]] && wrapped=$((wrapped + 1))
  done <<< "$plain"
  [ "$long" -eq 0 ]
  [ "$wrapped" -gt 5 ]
}

@test "--help: cool colors on a terminal, not with NO_COLOR" {
  command -v script > /dev/null || skip "no script command"
  run script -qec "'$FZX' --help" /dev/null < /dev/null
  [[ "$output" == *$'\e[1;38;5;39mCommands'* && "$output" == *$'\e[38;5;110mMODULE'* && "$output" == *$'\e[38;5;73m'* ]]
  [[ "$output" != *'38;5;114m'* && "$output" != *'38;5;180m'* && "$output" != *'38;5;79m'* ]]
  run script -qec "env NO_COLOR=1 '$FZX' --help" /dev/null < /dev/null
  [[ "$output" != *$'\e['* ]]
}

@test "--version and -V print the VERSION file" {
  run "$FZX" --version
  [ "$status" -eq 0 ]
  [ "$output" = "fzx $(< "$FZX_REPO/VERSION")" ]
  run "$FZX" -V
  [ "$output" = "fzx $(< "$FZX_REPO/VERSION")" ]
}

@test "--mode without a value fails with 2" {
  run "$FZX" --mode
  [ "$status" -eq 2 ]
}

@test "a module by its name alone; what is neither a module nor a command fails, naming the nearest" {
  run "$FZX" ps:all --dry-run
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == *ps:all* ]]
  run "$FZX" gti
  [ "$status" -eq 2 ]
  [[ "$output" == *"unknown module or command: gti (did you mean git?)"* ]]
  run "$FZX" --bogus
  [ "$status" -eq 2 ]
  [[ "$output" == *"unknown option: --bogus"* ]]
  # a module's own arguments, before or after it
  run "$FZX" --user -m counter --dry-run
  [ "$status" -eq 0 ]
}

@test "unknown module fails with 2" {
  run "$FZX" -m nope
  [ "$status" -eq 2 ]
  [[ "$output" == *"module not found: nope"* ]]
  [ -z "$(session_dirs)" ]
}

@test "runs fzf inside a session and removes the session afterwards" {
  STUB_FZF_OUT=item-1-a run "$FZX" -m counter
  [ "$status" -eq 0 ]
  [ "$output" = item-1-a ]
  [ -n "$(< "$BATS_TEST_TMPDIR/fzf.session")" ]
  grep -qx meta "$BATS_TEST_TMPDIR/fzf.sessiondir"
  [ -z "$(session_dirs)" ]
}

@test "passes fzf's exit code through" {
  STUB_FZF_RC=130 run "$FZX" -m counter
  [ "$status" -eq 130 ]
  [ -z "$(session_dirs)" ]
}

@test "--keep and FZX_KEEP=1 keep the session" {
  run "$FZX" --keep -m counter
  [ "$(session_dirs | wc -l)" -eq 1 ]
  FZX_KEEP=1 run "$FZX" -m counter
  [ "$(session_dirs | wc -l)" -eq 2 ]
}

@test "unrecognised args and args after -- go to the module" {
  run "$FZX" --keep -m counter --all -- --mode x
  local dir
  dir="$(session_dirs)"
  mapfile -d '' -t args < "$dir/meta/args"
  [ "${args[*]}" = "--all --mode x" ]
}

@test "bin/fzx: found through a symlink, or as \$FZX_ROOT/bin/fzx (callbacks) without resolving it" {
  ln -s "$FZX_REPO/bin/fzx" "$BATS_TEST_TMPDIR/fzx-link"
  run env -u FZX_ROOT "$BATS_TEST_TMPDIR/fzx-link" --version
  [ "$status" -eq 0 ] && [[ "$output" == "fzx "* ]]
  run env FZX_ROOT="$FZX_REPO" "$FZX_REPO/bin/fzx" --version
  [ "$status" -eq 0 ] && [[ "$output" == "fzx "* ]]
  # no readlink or dirname on the callback path
  local trace="$BATS_TEST_TMPDIR/trace"
  FZX_ROOT="$FZX_REPO" PS4='+ ' bash -x "$FZX_REPO/bin/fzx" --version 2> "$trace" > /dev/null
  ! grep -q 'readlink\|dirname' "$trace" || false
}

@test "core binds: start loads, reload key reruns the source, soft reload resumes, back" {
  run "$FZX" -m counter
  [ "$(fzf_bind start)" = "start:reload:$FZX _cb load" ]
  [ "$(fzf_bind ctrl-r)" = "ctrl-r:reload($FZX _cb source)" ]
  [ "$(fzf_bind alt-r)" = "alt-r:transform:$FZX _cb nav resume" ]
  [ "$(fzf_bind alt-left)" = "alt-left:transform:$FZX _cb nav back" ]
  # the root of a tree that is not kept: escape quits without a callback
  [ "$(fzf_bind esc)" = "esc:abort" ]
  ! fzf_bind ctrl-c || false
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --listen=$FZX_RUNTIME_DIR/sessions/"*"/fzf.sock "* ]]
  [[ " ${FZF_ARGS[*]} " == *" --with-shell=bash -c "* ]]
}

@test "escape: aborts at a root, the callback on child screens and on a kept tree's root" {
  run "$FZX" --keep -m counter
  [ "$status" -eq 0 ]
  local root child
  root="$(basename "$(session_dirs)")"
  [ "$(fzf_bind esc)" = "esc:transform:$FZX _cb nav escape" ]
  FZX_SESSION="$root" run "$FZX" _cb nav goto counter --child
  child="${output##* }"
  [ -d "$FZX_RUNTIME_DIR/sessions/$child" ]
  run "$FZX" --resume "$child"
  [ "$status" -eq 0 ]
  [ "$(fzf_bind esc)" = "esc:transform:$FZX _cb nav escape" ]
  # the same child under a root that is not kept still goes back
  rm -f -- "$FZX_RUNTIME_DIR/sessions/$root/meta/keep"
  run "$FZX" --resume "$child"
  [ "$(fzf_bind esc)" = "esc:transform:$FZX _cb nav escape" ]
}

@test "ESCDELAY: FZX_ESCDELAY reaches fzf (25 by default); a set ESCDELAY stays; empty leaves it alone" {
  export STUB_FZF_RUN='printf "%s" "${ESCDELAY-unset}" > "$BATS_TEST_TMPDIR/escdelay"'
  env -u ESCDELAY "$FZX" -m counter
  [ "$(cat "$BATS_TEST_TMPDIR/escdelay")" = 25 ]
  ESCDELAY=60 "$FZX" -m counter
  [ "$(cat "$BATS_TEST_TMPDIR/escdelay")" = 60 ]
  FZX_ESCDELAY=10 ESCDELAY=60 "$FZX" -m counter
  [ "$(cat "$BATS_TEST_TMPDIR/escdelay")" = 10 ]
  env -u ESCDELAY FZX_ESCDELAY= "$FZX" -m counter
  [ "$(cat "$BATS_TEST_TMPDIR/escdelay")" = unset ]
  # a screen fzf execs (navigation, resume) gets it too
  run "$FZX" --keep -m counter
  env -u ESCDELAY "$FZX" --resume "$(basename "$(session_dirs)")"
  [ "$(cat "$BATS_TEST_TMPDIR/escdelay")" = 25 ]
}

@test "the Escape key can be remapped; standalone keeps fzf's Escape behavior" {
  mkdir -p "$FZX_CONFIG_DIR"
  printf 'FZX_KEYS[escape]=ctrl-q\n' > "$FZX_CONFIG_DIR/config.sh"
  run "$FZX" -m ps
  [ "$status" -eq 0 ]
  [ "$(fzf_bind ctrl-q)" = "ctrl-q:abort" ]
  ! fzf_bind esc || false
  run "$FZX_REPO/modules/ps/module.sh"
  [ "$status" -eq 0 ]
  ! fzf_bind ctrl-q || false
  ! fzf_bind esc || false
}

@test "module opts are appended after the core opts" {
  run "$FZX" -m counter
  [ "$(fzf_flag --preview)" = "$FZX _cb preview {1}" ]
  [ "$(fzf_bind ctrl-x)" = "ctrl-x:execute-silent($FZX _cb action mark {+1})" ]
}

@test "user config overrides core keys" {
  mkdir -p "$FZX_CONFIG_DIR"
  echo 'FZX_KEYS[reload_hard]=ctrl-g' > "$FZX_CONFIG_DIR/config.sh"
  run "$FZX" -m counter
  [ "$(fzf_bind ctrl-g)" = "ctrl-g:reload($FZX _cb source)" ]
  run fzf_bind ctrl-r
  [ "$status" -eq 1 ]
}

@test "a module binding on a reserved key is skipped and logged; fzx's own keys are not checked" {
  mkdir -p "$FZX_CONFIG_DIR"
  printf 'FZX_KEYS[ps.children]=ctrl-f\nFZX_KEYS[back]=ctrl-b\n' > "$FZX_CONFIG_DIR/config.sh"
  run "$FZX" -m ps
  [ "$status" -eq 0 ]
  ! fzf_bind ctrl-f || false
  [ "$(fzf_bind ctrl-b)" = "ctrl-b:transform:$FZX _cb nav back" ]
  grep -q "key ctrl-f is reserved (FZX_RESERVED_KEYS); not bound for ps" "$LOG"
  # emptied, modules may take it
  printf 'FZX_KEYS[ps.children]=ctrl-f\nFZX_RESERVED_KEYS=()\n' > "$FZX_CONFIG_DIR/config.sh"
  run "$FZX" -m ps
  [[ "$(fzf_bind ctrl-f)" == "ctrl-f:transform:$FZX _cb nav goto ps --ppid"* ]]
}

@test "a failing <module>::opts fails with 1 without running fzf" {
  COUNTER_OPTS_FAIL=1 run "$FZX" -m counter
  [ "$status" -eq 1 ]
  [ ! -f "$BATS_TEST_TMPDIR/fzf.args" ]
  [ -z "$(session_dirs)" ]
}

@test "--dry-run prints the fzf command and leaves no session" {
  run "$FZX" -m counter --dry-run
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == "# module  counter:one ("* ]]
  [[ "${lines[1]}" == "# session "* ]]
  [ "${lines[2]}" = 'fzf \' ]
  [[ "$output" == *"--bind 'start:reload:$FZX _cb load'"* ]]
  [[ "$output" == *"--preview '$FZX _cb preview {1}'"* ]]
  [ "${lines[-1]}" = '  < /dev/null' ]
  [ ! -f "$BATS_TEST_TMPDIR/fzf.args" ]
  [ -z "$(session_dirs)" ]
}

@test "--resume of a missing session fails with 2" {
  run "$FZX" --resume nope
  [ "$status" -eq 2 ]
  [[ "$output" == *"no such session: nope"* ]]
  unset FZX_SESSION
  run "$FZX" --resume
  [ "$status" -eq 2 ]
}

@test "--resume reuses the session and its cache and does not clean up" {
  "$FZX" --keep -m counter
  local sid
  sid="$(basename "$(session_dirs)")"
  FZX_SESSION="$sid" "$FZX" _cb load > /dev/null

  STUB_FZF_OUT=picked run "$FZX" --resume "$sid"
  [ "$status" -eq 0 ]
  [ "$output" = picked ]
  [ "$(< "$BATS_TEST_TMPDIR/fzf.session")" = "$sid" ]
  [ -d "$FZX_RUNTIME_DIR/sessions/$sid" ]

  FZX_SESSION="$sid" run "$FZX" _cb load
  [ "$output" = $'one:item-1-a\none:item-1-b' ]
  [ "$(< "$COUNTER_FILE")" = 1 ]
}

@test "--resume defaults to \$FZX_SESSION (the soft reload path)" {
  "$FZX" --keep -m counter
  local sid
  sid="$(basename "$(session_dirs)")"
  FZX_SESSION="$sid" run "$FZX" --resume
  [ "$status" -eq 0 ]
  [ "$(< "$BATS_TEST_TMPDIR/fzf.session")" = "$sid" ]
  grep -q "$sid .* session resumed" "$LOG"
}

@test "--resume=SID form" {
  "$FZX" --keep -m counter
  local sid
  sid="$(basename "$(session_dirs)")"
  run "$FZX" --resume="$sid" --dry-run
  [ "$status" -eq 0 ]
  [ "${lines[1]}" = "# session $sid ($FZX_RUNTIME_DIR/sessions/$sid)" ]
}

@test "debug ls lists sessions with owner status" {
  "$FZX" --keep -m counter
  run "$FZX" debug ls
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == SESSION* ]]
  [[ "${lines[1]}" =~ counter:one\ +-\ +[0-9]+\ +dead ]]
}

@test "debug with an unknown subcommand fails with 2" {
  run "$FZX" debug bogus
  [ "$status" -eq 2 ]
}

@test "the first mode is the default and is exported to fzf" {
  "$FZX" --keep -m counter
  [ "$(< "$BATS_TEST_TMPDIR/fzf.mode")" = one ]
  [ "$(fzf_flag --header 2> /dev/null || true)" = "" ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --header=mode:one "* ]]
  [[ " ${FZF_ARGS[*]} " == *" --border-label= counter:one "* ]]
  [ "$(< "$(session_dirs)/state/mode")" = one ]
}

@test "-m module:mode starts in that mode" {
  run "$FZX" -m counter:two
  [ "$status" -eq 0 ]
  [ "$(< "$BATS_TEST_TMPDIR/fzf.mode")" = two ]
}

@test "-m module:unknown fails with 2 and leaves no session" {
  run "$FZX" -m counter:nine
  [ "$status" -eq 2 ]
  [[ "$output" == *"unknown mode for counter: nine (modes: one two three)"* ]]
  [ ! -f "$BATS_TEST_TMPDIR/fzf.args" ]
  [ -z "$(session_dirs)" ]
}

@test "modes are recorded in meta for callbacks" {
  "$FZX" --keep -m counter
  mapfile -d '' -t modes < "$(session_dirs)/meta/modes"
  [ "${modes[*]}" = "one two three" ]
}

@test "several modes: footer hints and mode keys are bound" {
  run "$FZX" -m counter
  [ "$(fzf_bind alt-0)" = "alt-0:transform:$FZX _cb mode next" ]
  [ "$(fzf_bind alt-9)" = "alt-9:transform:$FZX _cb mode prev" ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --footer="*one*two*three* ]]
}

@test "a module without modes has mode main and no footer or mode keys" {
  COUNTER_MODES="" run "$FZX" -m counter
  [ "$(< "$BATS_TEST_TMPDIR/fzf.mode")" = main ]
  run fzf_bind alt-0
  [ "$status" -eq 1 ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " != *" --footer="* ]]
}

@test "--resume restores the saved query and cursor position" {
  "$FZX" --keep -m counter
  local dir sid
  dir="$(session_dirs)"
  sid="${dir##*/}"
  printf 'my query' > "$dir/state/query"
  printf '5' > "$dir/state/pos"
  run "$FZX" --resume "$sid"
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --query=my query "* ]]
  [ "$(fzf_bind result-final)" = "result-final:pos(5)+unbind(result-final)" ]
}

@test "--resume does not restore the cursor when it was on the first line" {
  "$FZX" --keep -m counter
  local dir
  dir="$(session_dirs)"
  printf '1' > "$dir/state/pos"
  run "$FZX" --resume "${dir##*/}"
  run fzf_bind result-final
  [ "$status" -eq 1 ]
}

@test "--resume -m :mode switches mode; a module name is rejected" {
  "$FZX" --keep -m counter
  local sid
  sid="$(basename "$(session_dirs)")"
  run "$FZX" --resume "$sid" -m :three
  [ "$status" -eq 0 ]
  [ "$(< "$BATS_TEST_TMPDIR/fzf.mode")" = three ]
  [ "$(< "$FZX_RUNTIME_DIR/sessions/$sid/state/mode")" = three ]
  run "$FZX" --resume "$sid" -m counter:two
  [ "$status" -eq 2 ]
}

@test "--resume falls back to the first mode when the saved one no longer exists" {
  "$FZX" --keep -m counter:two
  local sid
  sid="$(basename "$(session_dirs)")"
  COUNTER_MODES="one three" run "$FZX" --resume "$sid"
  [ "$status" -eq 0 ]
  [ "$(< "$BATS_TEST_TMPDIR/fzf.mode")" = one ]
  grep -q "saved mode 'two' no longer exists, using one" "$LOG"
}

@test "a child session's label shows the path from the root" {
  "$FZX" --keep -m counter:two
  local root child
  root="$(basename "$(session_dirs)")"
  run env FZX_SESSION="$root" "$FZX" _cb nav goto counter:three --x
  child="${output% -m*}"
  child="${child##* }"
  FZX_ICONS=none run "$FZX" --resume "$child" -m :three --dry-run
  [[ "$output" == *"'--border-label= counter:two > counter:three '"* ]]
  run "$FZX" --resume "$child" -m :three --dry-run
  [[ "$output" == *"'--border-label= counter:two "$'\xef\x90\xb2'" counter:three '"* || "$output" == *'--border-label= counter:two '$'\357\220\262'' counter:three '* ]]
}

@test "the owner removes child sessions with the root" {
  STUB_FZF_RUN="'$FZX' _cb nav goto counter --x > /dev/null" run "$FZX" -m counter
  [ "$status" -eq 0 ]
  [ -z "$(session_dirs)" ]
  grep -q "session destroyed (and 1 children)" "$LOG"
}

@test "the owner leaves other trees alone" {
  "$FZX" --keep -m counter
  local other
  other="$(session_dirs)"
  run "$FZX" -m counter
  [ "$(session_dirs)" = "$other" ]
}

@test "a resumed launch execs fzf; the owner runs it as a child" {
  local pid sid
  STUB_FZF_RUN='printf "%s" "$$" > "$BATS_TEST_TMPDIR/fzf.pid"'
  export STUB_FZF_RUN

  "$FZX" --keep -m counter &
  pid=$!
  wait "$pid"
  [ "$(< "$BATS_TEST_TMPDIR/fzf.pid")" != "$pid" ]

  sid="$(basename "$(session_dirs)")"
  "$FZX" --resume "$sid" &
  pid=$!
  wait "$pid"
  [ "$(< "$BATS_TEST_TMPDIR/fzf.pid")" = "$pid" ]
  grep -q "$sid .* fzf exec module=counter" "$LOG"
}

@test "per-module history by default; FZX_HISTORY=0 leaves fzf's history alone" {
  run "$FZX" -m counter
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --history=$FZX_STATE_DIR/history/counter "* ]]
  [ -d "$FZX_STATE_DIR/history" ]
  FZX_HISTORY=0 run "$FZX" -m counter
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " != *" --history="* ]]
}

@test "FZX_FZF_COLORS is passed as --color" {
  mkdir -p "$FZX_CONFIG_DIR"
  echo 'FZX_FZF_COLORS="dark,hl:208"' > "$FZX_CONFIG_DIR/config.sh"
  run "$FZX" -m counter
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --color=dark,hl:208 "* ]]
}

@test "fzx config: unknown module fails with 2" {
  run "$FZX" config -m nope
  [ "$status" -eq 2 ]
}

@test "--resume: in the directory the session was started in" {
  mkdir "$BATS_TEST_TMPDIR/there" && cd "$BATS_TEST_TMPDIR/there"
  "$FZX" --keep -m counter
  cd /
  STUB_FZF_RUN='pwd > "$BATS_TEST_TMPDIR/pwd"' "$FZX" --resume "$(basename "$(session_dirs)")"
  [ "$(cat "$BATS_TEST_TMPDIR/pwd")" = "$(cd "$BATS_TEST_TMPDIR/there" && pwd)" ]
}
