#!/usr/bin/env bats
# step 3: persist policies, the persistent cache, gc of dead sessions, and popout

load test_helper

COUNTER_DIR="$(readlink -f "$BATS_TEST_DIRNAME/fixtures/modules/counter")"

setup() {
  setup_fzx
  stub_fzf
}

# FZX_PERSIST for the counter module, through the user's per-module config layer
persist() {
  mkdir -p "$FZX_CONFIG_DIR/modules/counter"
  echo "FZX_PERSIST=$1" > "$FZX_CONFIG_DIR/modules/counter/config.sh"
}

# a root session whose owner has already exited
dead_tree() {
  bash -c 'source "$1/lib/core.sh"; fzx::require log session; fzx::session_create counter "$2" "${@:3}"; printf %s "$FZX_SESSION"' \
    _ "$FZX_REPO" "$COUNTER_DIR" "$@"
}

# run fzx with a stub fzf that performs one load callback, like start:reload
run_with_load() {
  STUB_FZF_RUN="'$FZX' _cb load > /dev/null" run "$FZX" "$@"
}

@test "an invalid FZX_PERSIST fails with 1" {
  persist forever
  run "$FZX" -m counter
  [ "$status" -eq 1 ]
  [[ "$output" == *"invalid FZX_PERSIST: 'forever'"* ]]
  [ -z "$(session_dirs)" ]
}

@test "the resolved policy is recorded in meta" {
  persist cache:5m
  "$FZX" --keep -m counter
  [ "$(< "$(session_dirs)/meta/persist")" = cache:5m ]
}

@test "persist=none: every load runs the source and nothing is cached" {
  persist none
  "$FZX" --keep -m counter
  local sid
  sid="$(basename "$(session_dirs)")"
  FZX_SESSION="$sid" "$FZX" _cb load > /dev/null
  FZX_SESSION="$sid" run "$FZX" _cb load
  [ "$output" = $'one:item-2-a\none:item-2-b' ]
  [ -z "$(ls "$FZX_RUNTIME_DIR/sessions/$sid/data")" ]
}

@test "persist=session (default): nothing is written to the persistent cache" {
  run_with_load -m counter
  [ "$(< "$COUNTER_FILE")" = 1 ]
  [ ! -d "$FZX_CACHE_DIR/counter" ]
}

@test "persist=cache: a later run with the same args and cwd reuses the data" {
  persist cache:1h
  run_with_load -m counter --x
  [ -z "$(session_dirs)" ]
  run_with_load -m counter --x
  [ "$(< "$COUNTER_FILE")" = 1 ]
  grep -q 'load: persistent cache hit' "$LOG"
}

@test "persist=cache: a run without colors and a colored one do not serve each other" {
  persist cache:1h
  NO_COLOR=1 run_with_load -m counter --x
  NO_COLOR= run_with_load -m counter --x
  [ "$(< "$COUNTER_FILE")" = 2 ]
  # each its own again
  NO_COLOR=1 run_with_load -m counter --x
  NO_COLOR= run_with_load -m counter --x
  [ "$(< "$COUNTER_FILE")" = 2 ]
  # fzx rows keeps the same entries
  NO_COLOR= run "$FZX" rows counter --x
  NO_COLOR=1 run "$FZX" rows counter --x
  [ "$(< "$COUNTER_FILE")" = 2 ]
}

@test "persist=cache: different args miss the cache" {
  persist cache:1h
  run_with_load -m counter --x
  run_with_load -m counter --y
  [ "$(< "$COUNTER_FILE")" = 2 ]
}

@test "persist=cache: each mode is cached separately" {
  persist cache:1h
  run_with_load -m counter:one
  run_with_load -m counter:two
  [ "$(< "$COUNTER_FILE")" = 2 ]
  run_with_load -m counter:two
  [ "$(< "$COUNTER_FILE")" = 2 ]
}

@test "nopersist: a mode whose rows follow the query keeps no data, not even the session's" {
  mkdir -p "$FZX_CONFIG_DIR/modules/counter"
  printf 'mode  one  -  =\nmode  two  -  =  nopersist\n' > "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  local twice="'$FZX' _cb load > /dev/null; '$FZX' _cb load > /dev/null"
  # two loads in one session (alt-9 away and back): the second runs the source again
  STUB_FZF_RUN="$twice" run "$FZX" -m counter:two
  [ "$(< "$COUNTER_FILE")" = 2 ]
  [ -z "$(find "$FZX_RUNTIME_DIR" -path '*/data/*' -type f)" ]
  # a mode without the flag is served from the session's copy
  STUB_FZF_RUN="$twice" run "$FZX" -m counter:one
  [ "$(< "$COUNTER_FILE")" = 3 ]
}

@test "persist=cache: a mode flagged nopersist keeps nothing; the other modes persist" {
  persist cache:1h
  printf 'mode  one  -  =\nmode  two  -  =  nopersist\n' > "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  run_with_load -m counter:two
  run_with_load -m counter:two
  [ "$(< "$COUNTER_FILE")" = 2 ]
  [ ! -d "$FZX_CACHE_DIR/counter" ]
  run_with_load -m counter:one
  run_with_load -m counter:one
  [ "$(< "$COUNTER_FILE")" = 3 ]
}

@test "persist=cache: an entry older than the ttl is refreshed" {
  persist cache:1h
  run_with_load -m counter
  local file
  file="$(find "$FZX_CACHE_DIR/counter" -type f)"
  touch -d '2 hours ago' "$file"
  run_with_load -m counter
  [ "$(< "$COUNTER_FILE")" = 2 ]
  [ "$(find "$FZX_CACHE_DIR/counter" -type f -mmin -1 | wc -l)" -eq 1 ]
}

@test "persist=cache: a failing source leaves the persistent cache alone" {
  persist cache:1h
  run_with_load -m counter
  local file before
  file="$(find "$FZX_CACHE_DIR/counter" -type f)"
  before="$(< "$file")"
  "$FZX" --keep -m counter
  COUNTER_FAIL=1 FZX_SESSION="$(basename "$(session_dirs)")" run "$FZX" _cb source
  [ "$status" -eq 3 ]
  [ "$(< "$file")" = "$before" ]
}

@test "gc on start: sweeps trees whose owner died, children included" {
  local root child
  root="$(dead_tree)"
  child="$(FZX_SESSION="$root" "$FZX" _cb nav goto counter --x)"
  [ "$(session_dirs | wc -l)" -eq 2 ]
  run "$FZX" -m counter
  [ -z "$(session_dirs)" ]
  grep -q 'gc: removed 1 trees' "$LOG"
}

@test "gc on start: keeps --keep trees; gc --all removes them" {
  "$FZX" --keep -m counter
  run "$FZX" -m counter
  [ "$(session_dirs | wc -l)" -eq 1 ]
  run "$FZX" gc
  [ "$output" = "removed 0 session trees, 0 orphaned sessions, 0 cache files" ]
  run "$FZX" gc --all
  [ "$output" = "removed 1 session trees, 0 orphaned sessions, 0 cache files" ]
  [ -z "$(session_dirs)" ]
}

@test "gc: the temporary files of a source that is gone, not a running one's" {
  mkdir -p "$FZX_CACHE_DIR/tmp/4194999.aaaaaa"
  load_libs
  local mine
  fzx::mktemp mine -d
  touch "$mine/x" "$FZX_CACHE_DIR/tmp/4194999.aaaaaa/x"
  "$FZX" gc
  [ -e "$mine/x" ]
  [ ! -e "$FZX_CACHE_DIR/tmp/4194999.aaaaaa" ]
}

@test "runtime directory under /tmp: made closed to others; one that is not a directory is refused" {
  mkdir "$BATS_TEST_TMPDIR/t"
  run env -u XDG_RUNTIME_DIR -u FZX_RUNTIME_DIR TMPDIR="$BATS_TEST_TMPDIR/t" "$FZX" --version
  [ "$status" -eq 0 ]
  [ "$(stat -c %a "$BATS_TEST_TMPDIR/t/fzx-$UID")" = 700 ]
  # there and ours: taken as it is, no mkdir or chmod (every callback loads core)
  mkdir -p "$BATS_TEST_TMPDIR/logbin"
  local t
  for t in mkdir chmod; do
    printf '#!/bin/sh\necho %s >> %q\nexec %q "$@"\n' "$t" "$BATS_TEST_TMPDIR/forks" "$(type -P "$t")" > "$BATS_TEST_TMPDIR/logbin/$t"
    chmod +x "$BATS_TEST_TMPDIR/logbin/$t"
  done
  env -u XDG_RUNTIME_DIR -u FZX_RUNTIME_DIR TMPDIR="$BATS_TEST_TMPDIR/t" PATH="$BATS_TEST_TMPDIR/logbin:$PATH" \
    bash -c 'source "$1/lib/core.sh"' _ "$FZX_REPO"
  [ ! -e "$BATS_TEST_TMPDIR/forks" ]
  rmdir "$BATS_TEST_TMPDIR/t/fzx-$UID" && ln -s "$BATS_TEST_TMPDIR" "$BATS_TEST_TMPDIR/t/fzx-$UID"
  run env -u XDG_RUNTIME_DIR -u FZX_RUNTIME_DIR TMPDIR="$BATS_TEST_TMPDIR/t" "$FZX" --version
  [ "$status" -eq 1 ]
  [[ "$output" == *"is not a directory of yours"* ]]
}

@test "gc: leaves a session still being made alone (no owner yet); an old one goes" {
  local new old="$((EPOCHSECONDS - 60))-1-1" d
  new="$EPOCHSECONDS-1-1"
  for d in "$new" "$old"; do mkdir -p "$FZX_RUNTIME_DIR/sessions/$d/meta"; done
  # between its keys: none yet, the root alone, an owner file not written to yet
  "$FZX" gc --quiet
  [ -d "$FZX_RUNTIME_DIR/sessions/$new" ]
  [ ! -d "$FZX_RUNTIME_DIR/sessions/$old" ]
  printf %s "$new" > "$FZX_RUNTIME_DIR/sessions/$new/meta/root"
  : > "$FZX_RUNTIME_DIR/sessions/$new/meta/owner_pid"
  "$FZX" gc
  [ -d "$FZX_RUNTIME_DIR/sessions/$new" ]
  # an owner that died is no reason to wait
  printf 4194999 > "$FZX_RUNTIME_DIR/sessions/$new/meta/owner_pid"
  "$FZX" gc
  [ ! -d "$FZX_RUNTIME_DIR/sessions/$new" ]
}

@test "gc: leaves trees with a live owner alone" {
  load_libs log session
  fzx::session_create counter "$COUNTER_DIR"
  run "$FZX" gc --all
  [ "$(session_dirs | wc -l)" -eq 1 ]
}

@test "gc: a recycled owner pid does not keep a tree alive" {
  load_libs log session
  fzx::session_create counter "$COUNTER_DIR"
  printf '1' > "$FZX_SESSION_DIR/meta/owner_start"
  run "$FZX" gc
  [ -z "$(session_dirs)" ]
}

@test "gc: removes children whose root is gone" {
  local root
  root="$(dead_tree)"
  FZX_SESSION="$root" "$FZX" _cb nav goto counter --x > /dev/null
  rm -rf "$FZX_RUNTIME_DIR/sessions/$root/meta"
  run "$FZX" gc
  [ "$output" = "removed 0 session trees, 1 orphaned sessions, 0 cache files" ]
}

@test "gc: removes persistent cache entries older than FZX_CACHE_MAX_AGE_DAYS" {
  mkdir -p "$FZX_CACHE_DIR/m/k" "$FZX_CACHE_DIR/m/j"
  touch -d '8 days ago' "$FZX_CACHE_DIR/m/k/old"
  touch "$FZX_CACHE_DIR/m/j/new"
  run "$FZX" gc
  [ "$output" = "removed 0 session trees, 0 orphaned sessions, 1 cache files" ]
  [ ! -d "$FZX_CACHE_DIR/m/k" ]
  [ -f "$FZX_CACHE_DIR/m/j/new" ]
}

@test "gc: rotates the log past FZX_LOG_MAX_KB, replacing the old generation" {
  mkdir -p "$FZX_STATE_DIR"
  echo previous > "$LOG.1"
  head -c 3000 /dev/zero | tr '\0' x > "$LOG"
  run "$FZX" gc
  grep -q previous "$LOG.1"
  mkdir -p "$FZX_CONFIG_DIR"
  echo 'FZX_LOG_MAX_KB=2' > "$FZX_CONFIG_DIR/config.sh"
  run "$FZX" gc
  # the end of it, no more than the limit
  [ "$(wc -c < "$LOG.1")" -eq 2048 ]
  ! grep -q previous "$LOG.1" || false
  grep -q 'log rotated at' "$LOG"
  [ "$(wc -l < "$LOG")" -le 3 ]
}

@test "log: a running fzx keeps it bounded under a writer that has it open" {
  mkdir -p "$FZX_CONFIG_DIR" "$FZX_STATE_DIR"
  printf 'FZX_LOG_MAX_KB=16\nFZX_LOG_CHECK=1\n' > "$FZX_CONFIG_DIR/config.sh"
  # the stub fzf: something floods its stderr, opened on the log once, for 3 seconds
  cat > "$BATS_TEST_TMPDIR/flood" << 'SH'
timeout 2 yes 'a line of a runaway writer' 2> /dev/null | head -c 30000000 >> "$1"
sleep 1.5
SH
  STUB_FZF_RUN="bash '$BATS_TEST_TMPDIR/flood' '$LOG'" run "$FZX" -m counter
  [ "$(stat -c %s "$LOG")" -lt 16384 ]
  [ "$(stat -c %s "$LOG.1")" -le 16384 ]
  grep -q 'a line of a runaway writer' "$LOG.1"
  # and the check ends with fzx
  # (this test's: others run the same command beside it)
  local pid left=""
  for pid in $(pgrep -f "$FZX -m counter"); do
    tr '\0' '\n' < "/proc/$pid/environ" 2> /dev/null | grep -qxF "BATS_TEST_TMPDIR=$BATS_TEST_TMPDIR" && left+=" $pid"
  done
  [ -z "$left" ]
}

@test "gc: unknown option fails with 2" {
  run "$FZX" gc --bogus
  [ "$status" -eq 2 ]
}

# the placement cycle without split panes (whether tmux is installed must not matter)
two_placements() {
  mkdir -p "$FZX_CONFIG_DIR"
  echo 'FZX_PLACEMENTS=(inline popup)' > "$FZX_CONFIG_DIR/config.sh"
}

@test "popout outside tmux/Zellij rings the bell and changes nothing" {
  "$FZX" --keep -m counter
  local sid
  sid="$(basename "$(session_dirs)")"
  unset TMUX ZELLIJ
  FZX_SESSION="$sid" run "$FZX" _cb nav popout
  [ "$output" = bell ]
  [ ! -f "$FZX_RUNTIME_DIR/sessions/$sid/state/relaunch" ]
}

@test "popout toggles the tree's placement and restarts the current session" {
  two_placements
  "$FZX" --keep -m counter
  local sid dir
  sid="$(basename "$(session_dirs)")"
  dir="$FZX_RUNTIME_DIR/sessions/$sid"
  TMUX=fake FZF_QUERY=abc FZX_SESSION="$sid" run "$FZX" _cb nav popout
  [ "$output" = "become:$FZX --resume $sid" ]
  [ "$(< "$dir/state/placement")" = popup ]
  [ "$(< "$dir/state/query")" = abc ]
  TMUX=fake FZX_SESSION="$sid" run "$FZX" _cb nav popout
  [ ! -f "$dir/state/placement" ]
}

@test "popout from a child restarts the child; placement lives on the root" {
  two_placements
  "$FZX" --keep -m counter
  local root child
  root="$(basename "$(session_dirs)")"
  child="$(FZX_SESSION="$root" "$FZX" _cb nav goto counter --x)"
  child="${child##* }"
  TMUX=fake FZX_SESSION="$child" run "$FZX" _cb nav popout
  [ "$output" = "become:$FZX --resume $child" ]
  [ "$(< "$FZX_RUNTIME_DIR/sessions/$root/state/placement")" = popup ]
  [ ! -f "$FZX_RUNTIME_DIR/sessions/$child/state/placement" ]
}

@test "every launch in a popped-out tree asks for the popup, children included" {
  two_placements
  "$FZX" --keep -m counter
  local root child
  root="$(basename "$(session_dirs)")"
  child="$(FZX_SESSION="$root" "$FZX" _cb nav goto counter --x)"
  child="${child##* }"
  TMUX=fake FZX_SESSION="$child" "$FZX" _cb nav popout > /dev/null
  # no tmux answers for TMUX=fake: the popup is sized by the terminal's COLUMNS (FZX_POPUP_LAYOUTS)
  COLUMNS=100 LINES=40 TMUX=fake run "$FZX" --resume "$child"
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --popup=center,100% "* ]]
  COLUMNS=100 LINES=40 TMUX=fake run "$FZX" --resume "$root"
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --popup=center,100% "* ]]
}

@test "--popup starts in a popup inside tmux; custom options are passed through" {
  COLUMNS=100 LINES=40 TMUX=fake run "$FZX" -m counter --popup
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --popup=center,100% "* ]]
  TMUX=fake run "$FZX" -m counter --popup=top,40%
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --popup=top,40% "* ]]
}

@test "--popup outside tmux/Zellij runs inline and logs a warning" {
  unset TMUX ZELLIJ
  run "$FZX" -m counter --popup
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " != *" --popup"* ]]
  grep -q 'placement popup is not available here' "$LOG"
}

@test "FZX_POPUP_OPTS from config sets the default placement" {
  mkdir -p "$FZX_CONFIG_DIR"
  echo 'FZX_POPUP_OPTS="right,50%"' > "$FZX_CONFIG_DIR/config.sh"
  TMUX=fake run "$FZX" -m counter --popup
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --popup=right,50% "* ]]
}

@test "the popout key is bound" {
  run "$FZX" -m counter
  [ "$(fzf_bind 'ctrl-^')" = "ctrl-^:transform:$FZX _cb nav placement next" ]
}

@test "bin/fzx edited while fzf is open: it ends with fzf's status, reading nothing of the new file" {
  stub_fzf
  local d
  mkdir -p "$BATS_TEST_TMPDIR/co/bin"
  cp "$FZX_REPO/bin/fzx" "$BATS_TEST_TMPDIR/co/bin/fzx"
  for d in lib modules config; do ln -s "$FZX_REPO/$d" "$BATS_TEST_TMPDIR/co/$d"; done
  export CO="$BATS_TEST_TMPDIR/co/bin/fzx" STUB_FZF_RC=130
  # written over in place, as an editor does
  export STUB_FZF_RUN='yes "see it too)" | head -n 4000 > "$CO"'
  run env -u FZX_ROOT -u FZX_BIN "$CO" -m files
  [ "$(head -1 "$CO")" = "see it too)" ]
  [[ "$output" != *"syntax error"* ]]
  [ "$status" -eq 130 ]
}

@test "gc: an old lock file stays, an old cache file goes" {
  mkdir -p "$FZX_CACHE_DIR/x"
  touch -d '2020-01-01' "$FZX_CACHE_DIR/x/a.lock" "$FZX_CACHE_DIR/x/a.rows"
  "$FZX" gc
  [ -e "$FZX_CACHE_DIR/x/a.lock" ]
  [ ! -e "$FZX_CACHE_DIR/x/a.rows" ]
}

@test "gc: 0 days removes every cache file; a shell's half-written dump goes once its process is gone" {
  mkdir -p "$FZX_CACHE_DIR/m" "$FZX_STATE_DIR/shell" "$FZX_CONFIG_DIR"
  touch -d '10 minutes ago' "$FZX_CACHE_DIR/m/x"
  echo 'FZX_CACHE_MAX_AGE_DAYS=0' > "$FZX_CONFIG_DIR/config.sh"
  : > "$FZX_STATE_DIR/shell/dump.tsv"
  : > "$FZX_STATE_DIR/shell/dump.tsv.$$"
  : > "$FZX_STATE_DIR/shell/dump.tsv.99999999"
  run "$FZX" gc
  [ ! -e "$FZX_CACHE_DIR/m/x" ]
  [ -e "$FZX_STATE_DIR/shell/dump.tsv" ] && [ -e "$FZX_STATE_DIR/shell/dump.tsv.$$" ] && [ ! -e "$FZX_STATE_DIR/shell/dump.tsv.99999999" ] || false
}
