#!/usr/bin/env bats
# the tests module over fixture runs (each with its events.jsonl, as test-progress keeps them), a stub
# test-progress whose list --tsv names them, and a stub tmux

load test_helper

TM="$(readlink -f "$BATS_TEST_DIRNAME/../modules/tests")"

# run_dir <project> <id> <start JSON fields> <records...>: a run directory with its events.jsonl
run_dir() {
  local d="$TP/$1/$2" rec
  mkdir -p "$d"
  printf '{"t": "start", "run": "%s", "project": "%s", %s}\n' "$2" "$1" "$3" > "$d/events.jsonl"
  printf 'log of %s\n' "$2" > "$d/output.log"
  shift 3
  for rec; do printf '%s\n' "$rec" >> "$d/events.jsonl"; done
  printf '%s' "$d"
}

setup() {
  setup_fzx
  export NO_COLOR=1 FZX_ICONS=none TZ=UTC
  TP="$BATS_TEST_TMPDIR/tp" CALLS="$BATS_TEST_TMPDIR/calls"
  export TP CALLS
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  # beta: a git repository with the failing test's file
  BETA="$BATS_TEST_TMPDIR/beta"
  mkdir -p "$BETA/test"
  git -c init.defaultBranch=main init -q "$BETA"
  printf '#!/usr/bin/env bats\n\n@test "first" {\n  true\n}\n\n@test "second breaks" {\n  false\n}\n' > "$BETA/test/x.bats"
  # a live process for the running run's test-progress
  # (that SIGINT ends: the parallel runner starts the tests with it ignored)
  python3 -c 'import signal, time; signal.signal(signal.SIGINT, signal.SIG_DFL); time.sleep(300)' test-progress 3>&- &
  LIVE=$!
  export LIVE
  # 2026-12-02 12:00 UTC, the runs before it
  export TESTS_NOW=1796212800
  A1="$(run_dir alpha 20261201T100000Z-1 '"root": "/nonexistent/alpha", "cwd": "/nonexistent/alpha", "pid": 1, "tmux": {"session": "s", "window": "1", "pane": "%1"}' \
    '{"t": "end", "status": 0}')"
  A2="$(run_dir alpha 20261202T115500Z-2 '"root": "'"$BATS_TEST_TMPDIR"'/alpha", "cwd": "'"$BATS_TEST_TMPDIR"'/alpha", "pid": '"$LIVE"', "tmux": {"session": "work", "window": "2", "pane": "%9"}' \
    '{"t": "result", "n": 1, "status": "pass", "name": "ok"}')"
  B1="$(run_dir beta 20261202T110000Z-3 '"root": "'"$BETA"'", "cwd": "'"$BETA"'", "pid": 1' \
    '{"t": "result", "n": 1, "status": "pass", "name": "first", "file": "test/x.bats"}' \
    '{"t": "result", "n": 2, "status": "fail", "name": "second breaks", "file": "test/x.bats"}' \
    '{"t": "message", "n": 2, "text": " (in test file test/x.bats, line 7)"}' \
    '{"t": "message", "n": 2, "text": "   `false'"'"' failed"}' \
    '{"t": "end", "status": 1}')"
  C1="$(run_dir gamma 20261130T090000Z-4 '"root": "/nonexistent/gamma", "pid": 1' '{"t": "end", "status": 130, "aborted": true}')"
  mkdir -p "$BATS_TEST_TMPDIR/alpha"
  export A1 A2 B1 C1
  # path project id kind result passed failed skipped planned elapsed started host command, newest first
  printf '%s\n' \
    "$A2"$'\talpha\t20261202T115500Z-2\tbats\trunning\t1\t0\t0\t10\t300.0\t1796212500\thost\tbats test' \
    "$B1"$'\tbeta\t20261202T110000Z-3\tbats\tfailed(1)\t1\t1\t0\t2\t65.5\t1796209200\thost\tbats test' \
    "$A1"$'\talpha\t20261201T100000Z-1\tbats\tpassed\t10\t0\t2\t12\t3725.0\t1796119200\thost\tbats test' \
    "$C1"$'\tgamma\t20261130T090000Z-4\tgo\taborted\t3\t0\t0\t9\t12.0\t1796029200\thost\tgo test' > "$TP/list.tsv"
  cat > "$BATS_TEST_TMPDIR/bin/test-progress" << 'STUB'
#!/usr/bin/env bash
case "$1" in
  list) cat "$TP/list.tsv" ;;
  show) echo "SHOW ${*: -1}" ;;
  *) echo "test-progress $*" >> "$CALLS" ;;
esac
STUB
  cat > "$BATS_TEST_TMPDIR/bin/tmux" << 'STUB'
#!/usr/bin/env bash
echo "tmux $*" >> "$CALLS"
[[ "$1" == display-message ]] && echo "%9"
[[ "$1" == list-commands ]] && echo "new-pane (newp) [-AbCDdEfhIkKLMOPvWZ]"
exit 0
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/"*
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

teardown() {
  kill "$LIVE" 2> /dev/null || :
}

rows() { (cd "${2:-$BATS_TEST_TMPDIR}" && FZX_MODE="${1:-runs}" "$TM/source.sh"); }
action() { bash -c 'source "$1/lib/core.sh"; fzx::require log config; fzx::config_load "$2" tests; source "$2/actions.sh"; shift 2; "$@"' _ "$FZX_REPO" "$TM" "$@"; }

@test "runs: the active ones first, then newest first; a mark, project, kind, counts, duration and age" {
  run rows runs
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 4 ]
  [ "$(cut -f3 <<< "$output" | paste -sd' ')" = "alpha/20261202T115500Z-2 beta/20261202T110000Z-3 alpha/20261201T100000Z-1 gamma/20261130T090000Z-4" ]
  [ "$(cut -f4 <<< "$output" | paste -sd' ')" = "running passed failed aborted" ] || [ "$(cut -f4 <<< "$output" | paste -sd' ')" = "running failed passed aborted" ]
  # the counts padded to the widest (10/12 ⊘2), the durations right-aligned to the widest (1:02:05)
  [ "$(sed -n 1p <<< "$output" | cut -f2)" = "● alpha  bats  1/10         5:00  5m" ]
  [ "$(sed -n 2p <<< "$output" | cut -f2)" = "✗ beta   bats  1/2 ✗1       1:05  1h" ]
  # passed of the larger of planned and run: 10 passed, 2 skipped of 12
  [ "$(sed -n 3p <<< "$output" | cut -f2)" = "✓ alpha  bats  10/12 ⊘2  1:02:05  1d" ]
  [ "$(sed -n 4p <<< "$output" | cut -f2)" = "⊘ gamma  go    3/9          0:12  2d" ]
  [ "$(sed -n 1p <<< "$output" | cut -f1)" = "$A2" ]
}

@test "projects, failures, timeline" {
  run rows projects
  [ "$(cut -f3 <<< "$output" | paste -sd' ')" = "alpha/20261202T115500Z-2 beta/20261202T110000Z-3 gamma/20261130T090000Z-4" ]
  # each project's latest run with failures: its failing tests, the telling line after bats' location
  run rows failures
  [ "${#lines[@]}" -eq 1 ]
  [ "$(cut -f1 <<< "$output")" = "$B1"$'\x1f'2 ]
  [ "$(cut -f2 <<< "$output")" = "✗ beta   second breaks  \`false' failed" ]
  [ "$(cut -f3 <<< "$output")" = "beta/20261202T110000Z-3 #2 second breaks: \`false' failed" ]
  # the day on the first run of each day
  run rows timeline
  [ "${lines[0]}" != "${lines[0]#*$'\t'Wed 12-02  11:55  ● alpha}" ]
  [[ "$(cut -f2 <<< "${lines[1]}")" == "           11:00  ✗ beta"* ]]
  [[ "$(cut -f2 <<< "${lines[2]}")" == "Tue 12-01  10:00  ✓ alpha"* ]]
  [[ "$(cut -f2 <<< "${lines[3]}")" == "Mon 11-30  09:00  ⊘ gamma"* ]]
}

@test "lint runs: kept apart from test runs (a clean lint hides no failing tests), rerun as a lint, not flaky" {
  local l1 l2
  # beta: a clean lint after its failing tests; then a lint with a finding, newer still, in alpha
  l1="$(run_dir beta 20261202T113000Z-6 '"root": "'"$BETA"'", "pid": 1, "kind": "lint"' '{"t": "end", "status": 0}')"
  l2="$(run_dir alpha 20261202T114000Z-7 '"root": "'"$BATS_TEST_TMPDIR"'/alpha", "pid": 1, "kind": "lint"' \
    '{"t": "result", "n": 1, "status": "fail", "name": "lib/x.sh", "file": "lib/x.sh"}' \
    '{"t": "message", "n": 1, "text": "SC2086: quote this"}' '{"t": "end", "status": 1}')"
  { head -1 "$TP/list.tsv"
    printf '%s\talpha\t20261202T114000Z-7\tlint\tfailed(1)\t0\t1\t0\t1\t2\t1796210400\thost\tjust lint\n' "$l2"
    printf '%s\tbeta\t20261202T113000Z-6\tlint\tpassed\t3\t0\t0\t3\t2\t1796209800\thost\tjust lint\n' "$l1"
    tail -n +2 "$TP/list.tsv"; } > "$TP/list.new" && mv "$TP/list.new" "$TP/list.tsv"
  # projects: each project's newest test run and its newest lint
  run rows projects
  [ "$(cut -f3 <<< "$output" | paste -sd' ')" = "alpha/20261202T115500Z-2 alpha/20261202T114000Z-7 beta/20261202T113000Z-6 beta/20261202T110000Z-3 gamma/20261130T090000Z-4" ]
  # failures: beta's failing test still there behind its clean lint; alpha's lint finding too
  run rows failures
  [[ "$output" == *"second breaks"* ]]
  [[ "$output" == *"lib/x.sh"* ]]
  # flaky: lint runs are not test runs
  run rows flaky
  [[ "$output" != *"lib/x.sh"* ]]
  # rerun: a lint run as a lint, a test run as the tests, once each per project
  TMUX=/tmp/t,1,0 run action tests::action rerun "$l1" "$B1"
  [ "$status" -eq 0 ]
  [ "$(cat "$CALLS")" = "tmux new-window -a -c $BETA -n lint:beta -- test-progress lint -C $BETA
tmux new-window -a -c $BETA -n tests:beta -- test-progress -C $BETA" ]
}

@test "toggles: active, failed or aborted, this repository's" {
  FZX_TOGGLES=active run rows
  [ "$(cut -f3 <<< "$output")" = "alpha/20261202T115500Z-2" ]
  FZX_TOGGLES=failed run rows
  [ "$(cut -f4 <<< "$output" | paste -sd' ')" = "failed aborted" ]
  FZX_TOGGLES=here run rows runs "$BETA/test"
  [ "$(cut -f3 <<< "$output")" = "beta/20261202T110000Z-3" ]
  NO_COLOR=1 FZX_TOGGLES=here run rows failures "$BATS_TEST_TMPDIR/alpha"
  [ "$output" = $'\tno run with failures in '"${BATS_TEST_TMPDIR/#$HOME/\~}"'/alpha (the here toggle)' ]
}

@test "preview: a run is test-progress show; a failing test its name, file and messages" {
  run "$TM/preview.sh" "$B1"
  [ "$output" = "SHOW $B1" ]
  run "$TM/preview.sh" "$B1"$'\x1f'2
  [ "${lines[0]}" = "✗ second breaks" ]
  [ "${lines[1]}" = "test/x.bats" ]
  [[ "$output" == *" (in test file test/x.bats, line 7)"*"\`false' failed"* ]]
}

@test "show: an active run in tmux goes to its pane; otherwise, or a finished one, is replayed" {
  TMUX=/tmp/t,1,0 run action tests::action show "$A2"
  [ "$status" -eq 0 ]
  [ "$(cat "$CALLS")" = $'tmux display-message -p -t %9 #{pane_id}\ntmux switch-client -t %9 ; select-window -t %9 ; select-pane -t %9' ]
  rm -f "$CALLS"
  TMUX="" run action tests::action show "$A2"
  [ "$(cat "$CALLS")" = "test-progress watch -r bar --hold -- $A2" ]
  rm -f "$CALLS"
  TMUX=/tmp/t,1,0 run action tests::action show "$B1"$'\x1f'2
  [ "$(cat "$CALLS")" = "test-progress watch -r bar --hold -- $B1" ]
}

@test "go targets: a failing test's file at its line (bats' location, else the line naming it), a run's root" {
  run action tests::go_targets "$B1"$'\x1f'2 "$A2"
  [ "${lines[0]}" = "$BETA/test/x.bats"$'\t'7 ]
  [ "${lines[1]}" = "$BATS_TEST_TMPDIR/alpha" ]
  # without the location message: the line where the name is
  sed -i '/in test file/d' "$B1/events.jsonl"
  run action tests::go_targets "$B1"$'\x1f'2
  [ "$output" = "$BETA/test/x.bats"$'\t'7 ]
}

@test "rerun and follow: once per project in tmux, from its root; refused outside tmux" {
  TMUX=/tmp/t,1,0 run action tests::action rerun "$B1" "$B1"$'\x1f'2
  [ "$status" -eq 0 ]
  [ "$(cat "$CALLS")" = "tmux new-window -a -c $BETA -n tests:beta -- test-progress -C $BETA" ]
  rm -f "$CALLS"
  TMUX=/tmp/t,1,0 FZX_ORIGIN_PANE=%3 run action tests::action follow "$B1"
  [ "$(cat "$CALLS")" = "tmux split-window -h -l 45% -t %3 -c $BETA -- test-progress watch --follow beta" ]
  rm -f "$CALLS"
  TMUX=/tmp/t,1,0 FZX_ORIGIN_PANE=%3 FZX_SIDE_PANE=float run action tests::action follow "$B1"
  [ "$(tail -1 "$CALLS")" = "tmux new-pane -A -x 45% -y 100% -X 55% -Y 0 -t %3 -c $BETA -- test-progress watch --follow beta" ]
  # a root that is gone says so
  TMUX=/tmp/t,1,0 run action tests::action rerun "$C1"
  [ "$status" -eq 1 ]
  [[ "$output" == *"gamma: no project directory (/nonexistent/gamma)"* ]]
  TMUX="" run action tests::action rerun "$B1"
  [ "$status" -eq 1 ]
  [[ "$output" == *"rerun needs tmux"* ]]
}

@test "stop: SIGINT to an active run's test-progress; a finished one is refused" {
  run action tests::action stop "$A2"
  [ "$status" -eq 0 ]
  local i
  for ((i = 0; i < 30; i++)); do kill -0 "$LIVE" 2> /dev/null || break; sleep 0.1; done
  ! kill -0 "$LIVE" 2> /dev/null || false
  run action tests::action stop "$B1"
  [ "$status" -eq 1 ]
  [[ "$output" == *"beta/20261202T110000Z-3 is not running"* ]]
}

@test "stop: a pid that is another process's now is left alone" {
  sleep 60 3>&- &
  local other=$! dir
  dir="$(run_dir alpha 20261202T115900Z-9 '"root": "/x", "cwd": "/x", "pid": '"$other")"
  run action tests::action stop "$dir"
  [ "$status" -eq 1 ]
  kill -0 "$other"
  kill "$other"
}

@test "log and dashboard" {
  PAGER=cat run action tests::action log "$B1"$'\x1f'2
  [ "$output" = "log of 20261202T110000Z-3" ]
  run action tests::action dashboard
  [ "$(cat "$CALLS")" = "test-progress dashboard" ]
}

@test "under fzx: enter shows the run, the keys bound, a run is its directory across reloads" {
  stub_fzf
  run "$FZX" -m tests
  [ "$status" -eq 0 ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --id-nth=1 "* && " ${FZF_ARGS[*]} " == *" --accept-nth=3 "* ]]
  [[ "$(fzf_bind enter)" == "enter:execute($FZX _cb action show {+s1})"* ]]
  [[ "$(fzf_bind ctrl-e)" == *"go"* && "$(fzf_bind alt-enter)" == *"rerun"* && "$(fzf_bind ctrl-x)" == *"stop"* ]]
  [[ "$(fzf_bind alt-l)" == *"log"* && "$(fzf_bind alt-D)" == *"dashboard"* && "$(fzf_bind ctrl-l)" == *"follow"* ]]
}

@test "watcher: started while a run is going, stopped when none is; it posts a reload that keeps the focus" {
  stub_fzf
  run "$FZX" -m tests --keep
  local sid dir pgid i
  sid="$(basename "$(session_dirs)")" dir="$FZX_RUNTIME_DIR/sessions/$sid"
  /usr/bin/python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$dir/fzf.sock"
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "${@: -1}" >> "%s/posts"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/bin/curl"
  chmod +x "$BATS_TEST_TMPDIR/bin/curl"
  FZX_TESTS_INTERVAL=0.2 FZX_SESSION="$sid" "$FZX" _cb source > /dev/null
  pgid="$(cat "$dir/state/bg_pgid")"
  kill -0 -- "-$pgid"
  for ((i = 0; i < 100; i++)); do [[ -s "$BATS_TEST_TMPDIR/posts" ]] && break; sleep 0.1; done
  [ "$(head -1 "$BATS_TEST_TMPDIR/posts")" = "track-current+reload-sync($FZX _cb source)" ]
  # no second reload before the first is in (the stub fzf runs none): then one, the interval after it
  sleep 1
  [ "$(wc -l < "$BATS_TEST_TMPDIR/posts")" -eq 1 ]
  : > "$dir/state/tests_loaded"
  for ((i = 0; i < 50; i++)); do [ "$(wc -l < "$BATS_TEST_TMPDIR/posts")" -ge 2 ] && break; sleep 0.1; done
  [ "$(wc -l < "$BATS_TEST_TMPDIR/posts")" -eq 2 ]
  # the run ends: the next load stops it
  sed -i '1s/\trunning\t/\tpassed\t/' "$TP/list.tsv"
  FZX_SESSION="$sid" "$FZX" _cb source > /dev/null
  [ ! -e "$dir/state/bg_pgid" ]
  for ((i = 0; i < 30; i++)); do kill -0 -- "-$pgid" 2> /dev/null || break; sleep 0.1; done
  ! kill -0 -- "-$pgid" 2> /dev/null || false
}

@test "menu: applicable with test-progress; summary counts runs going and failed today" {
  source "$TM/manifest.sh"
  tests::applicable tests
  # failed today: started after midnight here
  sed -i "2s/\t1796209200\t/\t$(date +%s)\t/" "$TP/list.tsv"
  [ "$(tests::summary tests)" = "1 running, 1 failed today" ]
  FZX_TESTS_CMD=nonexistent-test-progress run tests::applicable tests
  [ "$status" -ne 0 ]
}

@test "flaky: tests that passed in some of a project's runs and failed in others, with the counts and the load" {
  local d e
  d="$(run_dir beta 20261202T100000Z-5 '"root": "'"$BETA"'", "pid": 1, "load": 3' \
    '{"t": "result", "n": 1, "status": "pass", "name": "first", "file": "test/x.bats"}' \
    '{"t": "result", "n": 3, "status": "pass", "name": "second breaks", "file": "test/x.bats"}' \
    '{"t": "result", "n": 4, "status": "fail", "name": "always", "file": "test/x.bats"}' '{"t": "end", "status": 1}')"
  printf '%s\tbeta\t20261202T100000Z-5\tbats\tfailed(1)\t2\t1\t0\t3\t60\t1796205600\thost\tbats test\n' "$d" >> "$TP/list.tsv"
  run rows flaky
  [ "${#lines[@]}" -eq 1 ]
  # the latest failure's run and number
  [ "$(cut -f1 <<< "$output")" = "$B1"$'\x1f'2 ]
  [[ "$output" == *"second breaks"*"failed 1 of 2"* ]]
}

@test "flaky and failures: a finished run's outcomes are kept (read again when it changes); no watcher" {
  local d kept
  d="$(run_dir beta 20261202T100000Z-5 '"root": "'"$BETA"'", "pid": 1, "load": 3' \
    '{"t": "result", "n": 1, "status": "pass", "name": "first", "file": "test/x.bats"}' \
    '{"t": "result", "n": 3, "status": "pass", "name": "second breaks", "file": "test/x.bats"}' '{"t": "end", "status": 0}')"
  printf '%s\tbeta\t20261202T100000Z-5\tbats\tpassed\t2\t0\t0\t2\t60\t1796205600\thost\tbats test\n' "$d" >> "$TP/list.tsv"
  run rows flaky
  [[ "$output" == *"second breaks"*"failed 1 of 2"* ]]
  kept="$FZX_CACHE_DIR/tests/outcomes/${d//\//%}"
  [ -s "$kept" ]
  # the kept outcomes are read, not the run's events, while the run is unchanged
  sed -i 's/"name": "second breaks"/"name": "renamed"/' "$d/events.jsonl"
  touch -d '-1 hour' "$d/events.jsonl"
  run rows flaky
  [[ "$output" == *"second breaks"* && "$output" != *renamed* ]]
  touch "$d/events.jsonl"
  run rows flaky
  [[ "$output" != *"second breaks"*"failed 1 of 2"* ]]
  # a run still going (no end yet) is read every time, never kept
  local going
  going="$(run_dir beta 20261202T120000Z-6 '"root": "'"$BETA"'", "pid": 1, "load": 2' \
    '{"t": "result", "n": 3, "status": "fail", "name": "second breaks", "file": "test/x.bats"}')"
  printf '%s\tbeta\t20261202T120000Z-6\tbats\tfailed(1)\t1\t1\t0\t2\t60\t1796209200\thost\tbats test\n' "$going" >> "$TP/list.tsv"
  run rows flaky
  [ ! -e "$FZX_CACHE_DIR/tests/outcomes/${going//\//%}" ]
  # flaky and failures start no watcher, even with a run going
  stub_fzf
  run "$FZX" -m tests:flaky --keep
  local sid
  sid="$(basename "$(session_dirs | head -1)")"
  FZX_SESSION="$sid" "$FZX" _cb source > /dev/null
  [ ! -e "$FZX_RUNTIME_DIR/sessions/$sid/state/bg_pgid" ]
}

@test "failures: a run whose last line is cut short still gives its failures" {
  local before
  before="$(FZX_MODE=failures "$TM/source.sh")"
  [[ "$before" == *"second breaks"* ]]
  printf '{"t": "res' >> "$B1/events.jsonl"
  FZX_MODE=failures run "$TM/source.sh"
  [[ "$output" == *"second breaks"* ]]
}

@test "failures: more than one argument holds (128 KB), a name with a backslash as it is" {
  local i
  for ((i = 3; i < 1100; i++)); do
    printf '{"t": "result", "n": %d, "status": "fail", "name": "long %0140d a\\\\b", "file": "test/x.bats"}\n' "$i" "$i"
  done >> "$B1/events.jsonl"
  run rows failures
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 1098 ]
  [[ "${lines[5]}" == *'a\b'* && "${lines[5]}" != *'a\\b'* ]]
}
