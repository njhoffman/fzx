#!/usr/bin/env bats
# step 5: manifests, the menu module, cached summaries and opening entries

load test_helper

MENU_DIR="$(readlink -f "$BATS_TEST_DIRNAME/../modules/menu")"

setup() {
  setup_fzx
  load_libs log session menu
  # every real module's applicable check runs in these listings: a loaded machine (the parallel suite beside
  # another) takes them past the 2s default and entries drop out; a test of the timeout sets its own
  export FZX_APPLICABLE_TIMEOUT=10
}

# a root menu session attached in the test shell
menu_session() {
  fzx::session_create menu "$MENU_DIR"
}

# summaries from the fixture modules only: the real ones run real tools (zoxide can block for half a
# minute on an unreachable mount), which these tests must not depend on
fixture_modules() {
  export FZX_MODULE_PATH="$BATS_TEST_DIRNAME/fixtures/modules"
}

# menu entry lines without colors, as "id|display" (group headers and the empty header field left out)
plain_lines() {
  "$FZX" _cb source | sed 's/\x1b\[[0-9;:]*m//g; /^@/d; s/\t[^\t]*\t[^\t]*$//; s/\t/|/'
}

# entry <id>: the plain line of one entry (real modules list alongside the fixtures, in name order)
entry() {
  printf '%s\n' "${lines[@]}" | grep -m1 -F "$1|"
}

@test "fzx::entry: stores args quoted, no args as empty" {
  FZX_ENTRY_TARGETS=() FZX_ENTRY_DESCS=() FZX_ENTRY_ARGS=()
  fzx::entry a "first"
  fzx::entry b:m "second" --x "a b" ""
  [ "${FZX_ENTRY_ARGS[0]}" = "" ]
  fzx::menu_entry_args 0
  [ "${#FZX_ARGS[@]}" -eq 0 ]
  fzx::menu_entry_args 1
  [ "${#FZX_ARGS[@]}" -eq 3 ]
  [ "${FZX_ARGS[1]}" = "a b" ] && [ "${FZX_ARGS[2]}" = "" ] || false
}

@test "menu_modules: modules with a manifest, first path wins, menu excluded" {
  mkdir -p "$BATS_TEST_TMPDIR/mods/ps" "$BATS_TEST_TMPDIR/mods/nomanifest"
  touch "$BATS_TEST_TMPDIR/mods/ps/manifest.sh" "$BATS_TEST_TMPDIR/mods/nomanifest/module.sh"
  FZX_MODULE_PATH="$BATS_TEST_TMPDIR/mods:$FZX_MODULE_PATH"
  run fzx::menu_modules
  [[ "$output" == *"$(printf 'counter\t%s' "$BATS_TEST_DIRNAME/fixtures/modules/counter")"* ]]
  [[ "$output" == *"$(printf 'ps\t%s' "$BATS_TEST_TMPDIR/mods/ps")"* ]]
  [ "$(printf '%s\n' "${lines[@]}" | grep -c '^ps')" -eq 1 ]
  [[ "$output" != *nomanifest* && "$output" != *$'\n'menu$'\t'* ]]
}

@test "source: one line per applicable entry with a stable id" {
  menu_session
  run plain_lines
  # the module's icon first (blank: the fixture sets none)
  [[ "$(entry 'counter#counter')" == "counter#counter|  counter "*"Counter in its first mode"* ]]
  [[ "$(entry 'counter#counter:two --x a\ b')" == 'counter#counter:two --x a\ b|  counter:two --x a\ b '*"Counter in mode two"* ]]
  [[ "$output" == *$'\n'"ps#ps|"?" ps "* ]]
}

@test "source: a mode's own icon and color, else the module's, else the target color" {
  mkdir -p "$BATS_TEST_TMPDIR/mods/iconed"
  cat > "$BATS_TEST_TMPDIR/mods/iconed/config.sh" << 'EOF'
FZX_ICON="M"
FZX_ICON_MODES[grep]="G"
FZX_COLORS[iconed_icon]="38;5;75"
FZX_COLORS[iconed_icon_grep]="38;5;170"
EOF
  cat > "$BATS_TEST_TMPDIR/mods/iconed/manifest.sh" << 'EOF'
iconed::manifest() {
  fzx::entry iconed "default mode"
  fzx::entry iconed:grep "grep mode"
  fzx::entry iconed:dirs "a mode without its own icon"
}
EOF
  export FZX_MODULE_PATH="$BATS_TEST_TMPDIR/mods:$FZX_MODULE_PATH"
  menu_session
  run "$FZX" _cb source
  [[ "$output" == *$'iconed#iconed\t\e[38;5;75mM\e[0m '* ]]
  [[ "$output" == *$'iconed#iconed:grep\t\e[38;5;170mG\e[0m '* ]]
  [[ "$output" == *$'iconed#iconed:dirs\t\e[38;5;75mM\e[0m '* ]]
  # the next module starts from the defaults: no icon, the target color
  [[ "$output" == *$'counter#counter:two --x a\\ b\t\e[1;38;5;111m \e[0m '* ]]
  FZX_ICONS=unicode run plain_lines
  [[ "$(entry 'iconed#iconed:grep')" == 'iconed#iconed:grep|iconed:grep '* ]]
}

@test "source: applicable hides an entry without renumbering the others" {
  # a module of three entries alone on the path (the real modules' checks are slow under load, and beside
  # the point): the middle one hidden, the last keeps its number
  mkdir -p "$BATS_TEST_TMPDIR/mods/trio"
  cat > "$BATS_TEST_TMPDIR/mods/trio/manifest.sh" << 'EOF'
trio::manifest() {
  fzx::entry trio "Trio one"
  fzx::entry trio:two "Trio two"
  fzx::entry trio:three "Trio three"
}
trio::applicable() { [[ "$1" != trio:two ]]; }
EOF
  export FZX_MODULE_PATH="$BATS_TEST_TMPDIR/mods"
  menu_session
  run plain_lines
  [ -n "$(entry 'trio#trio')" ] && [ -n "$(entry 'trio#trio:three')" ] || false
  [[ "$(entry 'trio#trio:three')" == *"Trio three"* ]]
  [[ "$output" != *trio#trio:two* ]]
}

@test "source: a broken manifest drops only its module" {
  mkdir -p "$BATS_TEST_TMPDIR/mods/broken"
  printf 'broken::manifest() { return 1; }\n' > "$BATS_TEST_TMPDIR/mods/broken/manifest.sh"
  mkdir -p "$BATS_TEST_TMPDIR/mods/syntax"
  printf 'syntax::manifest() { (( ; }\n' > "$BATS_TEST_TMPDIR/mods/syntax/manifest.sh"
  export FZX_MODULE_PATH="$BATS_TEST_TMPDIR/mods:$FZX_MODULE_PATH"
  menu_session
  run plain_lines
  [[ "$output" != *broken* && "$output" != *syntax* ]]
  [ -n "$(entry 'counter#counter')" ]
  grep -q 'menu: manifest of syntax failed' "$LOG"
}

@test "source: modules are listed at once; one over FZX_APPLICABLE_TIMEOUT is left out and logged" {
  mkdir -p "$BATS_TEST_TMPDIR/mods/aaslow" "$BATS_TEST_TMPDIR/mods/zslow"
  cat > "$BATS_TEST_TMPDIR/mods/aaslow/manifest.sh" << 'EOF2'
aaslow::manifest() { fzx::entry aaslow "slow but in time"; }
aaslow::applicable() { sleep 0.4; }
EOF2
  cat > "$BATS_TEST_TMPDIR/mods/zslow/manifest.sh" << 'EOF2'
zslow::manifest() { fzx::entry zslow "too slow"; }
zslow::applicable() { sleep 60; }
EOF2
  # margins for the parallel suite, where every module's manifest is read at once on a loaded machine
  # (the bound only has to be well under zslow's 60s: it shows zslow was cut off, not waited for)
  export FZX_MODULE_PATH="$BATS_TEST_TMPDIR/mods:$FZX_MODULE_PATH" FZX_APPLICABLE_TIMEOUT=10
  menu_session
  fzx::state_set mode list
  local start=$EPOCHSECONDS
  run plain_lines
  ((EPOCHSECONDS - start < 40))
  # in module order, the slow one in time included
  [[ "${lines[0]}" == "aaslow#aaslow|"* ]]
  [ -n "$(entry 'counter#counter')" ]
  [[ "$output" != *zslow* ]]
  grep -q 'menu: zslow took over 10s, left out' "$LOG"
}

@test "refresh: writes stale summaries, asks for one reload, then is quiet" {
  fixture_modules
  menu_session
  run "$FZX" _cb transform refresh
  [ "$output" = "reload:$FZX _cb source" ]
  run plain_lines
  [[ "${lines[0]}" == *"summary of counter" ]]
  [[ "${lines[1]}" == *"summary of counter:two --x a b" ]]
  run "$FZX" _cb transform refresh
  [ -z "$output" ]
  [ "$(wc -l < "$COUNTER_FILE.summaries")" -eq 2 ]
}

@test "refresh: summaries run in a process group of their own, without the terminal; the group is recorded while it runs" {
  fixture_modules
  menu_session
  local probe="$BATS_TEST_TMPDIR/probe" pgid sid tty
  COUNTER_SUMMARY_PROBE="$probe" COUNTER_SUMMARY_SLEEP=2 "$FZX" _cb transform refresh > /dev/null &
  local job=$!
  local i
  for i in $(seq 50); do [[ -s "$FZX_SESSION_DIR/state/bg_pgid" ]] && break; sleep 0.1; done
  [ -s "$FZX_SESSION_DIR/state/bg_pgid" ]
  wait "$job"
  read -r pgid sid tty < "$probe"
  # not the test's group; its own session; no controlling terminal
  [ "$pgid" != "$(ps -o pgid= -p $$ | tr -d ' ')" ] && [ "$pgid" = "$sid" ] && [ "$tty" = "?" ] || false
  # done: the group is forgotten
  [ ! -e "$FZX_SESSION_DIR/state/bg_pgid" ]
}

@test "refresh: a nav action that stays on the screen (back at the root: a bell) leaves the refresh running" {
  fixture_modules
  menu_session
  COUNTER_SUMMARY_SLEEP=60 FZX_SUMMARY_TIMEOUT=90 "$FZX" _cb transform refresh > /dev/null &
  local job=$! i pgid
  for i in $(seq 50); do [[ -s "$COUNTER_FILE.summaries" ]] && break; sleep 0.1; done
  [ -s "$FZX_SESSION_DIR/state/bg_pgid" ]
  pgid="$(cat "$FZX_SESSION_DIR/state/bg_pgid")"
  run "$FZX" _cb nav back
  [ "$output" = bell ]
  # still there, and still running
  [ "$(cat "$FZX_SESSION_DIR/state/bg_pgid")" = "$pgid" ]
  kill -0 -- "-${pgid%% *}" 2> /dev/null
  ! grep -q "background job .* stopped" "$LOG"
  # then leaving stops it
  run "$FZX" _cb nav escape
  [ "$output" = abort ]
  wait "$job" || :
  [ ! -e "$FZX_SESSION_DIR/state/bg_pgid" ]
}

@test "refresh: leaving the menu stops a refresh still running; a pid that is not the session's is left alone" {
  fixture_modules
  menu_session
  local start=$EPOCHSECONDS
  COUNTER_SUMMARY_SLEEP=60 FZX_SUMMARY_TIMEOUT=90 "$FZX" _cb transform refresh > /dev/null &
  local job=$! i
  for i in $(seq 50); do [[ -s "$COUNTER_FILE.summaries" ]] && break; sleep 0.1; done
  [ -s "$FZX_SESSION_DIR/state/bg_pgid" ]
  # any navigation away: here the menu's escape at the root, which aborts
  run "$FZX" _cb nav escape
  [ "$output" = abort ]
  wait "$job" || :
  # well under the summary's 60s: the refresh was stopped, not waited for
  ((EPOCHSECONDS - start < 40))
  [ ! -e "$FZX_SESSION_DIR/state/bg_pgid" ]
  grep -q "background job .* stopped" "$LOG"
  # the killed summary's temp file is fzx::mktemp's, not one beside the cache, and gc removes it
  [ -z "$(find "$FZX_CACHE_DIR/summary" -name '*.[0-9]*' 2> /dev/null)" ]
  "$FZX" gc > /dev/null
  [ -z "$(ls -A "$FZX_CACHE_DIR/tmp" 2> /dev/null)" ]
  # a recorded group led by a process of another session (a pid used again) is not signalled; one of this
  # session's is
  local pidfile="$BATS_TEST_TMPDIR/leader" other
  env -u FZX_SESSION setsid bash -c 'echo $$ > "$1"; exec sleep 30' _ "$pidfile" &
  for i in $(seq 50); do [[ -s "$pidfile" ]] && break; sleep 0.1; done
  other="$(< "$pidfile")"
  fzx::state_set bg_pgid "$other"
  run "$FZX" _cb nav escape
  kill -0 "$other"
  kill "$other"
  rm -f "$pidfile"
  setsid bash -c 'echo $$ > "$1"; exec sleep 30' _ "$pidfile" &
  for i in $(seq 50); do [[ -s "$pidfile" ]] && break; sleep 0.1; done
  other="$(< "$pidfile")"
  fzx::state_set bg_pgid "$other"
  run "$FZX" _cb nav escape
  for i in $(seq 30); do kill -0 "$other" 2> /dev/null || break; sleep 0.1; done
  ! kill -0 "$other" 2> /dev/null || false
}

@test "refresh: summaries older than FZX_SUMMARY_TTL are recomputed" {
  fixture_modules
  menu_session
  "$FZX" _cb transform refresh > /dev/null
  find "$FZX_CACHE_DIR/summary" -name 'counter@*' | head -1 | xargs touch -d '10 minutes ago'
  run "$FZX" _cb transform refresh
  [ "$output" = "reload:$FZX _cb source" ]
  [ "$(wc -l < "$COUNTER_FILE.summaries")" -eq 3 ]
}

@test "summary cache: keyed by what the entry opens, not its position in the manifest" {
  load_libs menu
  local a b c
  FZX_ENTRY_TARGETS=(x:one x:two) FZX_ENTRY_ARGS=("" "")
  fzx::summary_path a x 1
  # x:one dropped from the manifest: x:two is now entry 0 and keeps its summary
  FZX_ENTRY_TARGETS=(x:two) FZX_ENTRY_ARGS=("")
  fzx::summary_path b x 0
  [ "$a" = "$b" ]
  # the same target with other args is another entry
  FZX_ENTRY_ARGS=("--y")
  fzx::summary_path c x 0
  [ "$c" != "$b" ]
}

@test "summary cache: a module's summary_key adds to the key, asked once per module and listing" {
  load_libs menu
  local a b c d e
  FZX_ENTRY_TARGETS=(x:one x:two) FZX_ENTRY_ARGS=("" "")
  fzx::summary_path a x 0
  x::summary_key() { printf '%s\n' "$KEYV"; printf 'x\n' >> "$BATS_TEST_TMPDIR/asked"; }
  KEYV=1 fzx::summary_path b x 0
  KEYV=1 fzx::summary_path c x 1
  [ "$a" != "$b" ] && [ "$b" != "$c" ] || false
  # the other entry, and a changed key, reuse what the first entry asked: one listing, one key
  KEYV=2 fzx::summary_path d x 0
  [ "$d" = "$b" ]
  [ "$(wc -l < "$BATS_TEST_TMPDIR/asked")" -eq 1 ]
  # the next listing (a new process) asks again
  _FZX_SUMMARY_KEYS=()
  KEYV=2 fzx::summary_path e x 0
  [ "$e" != "$b" ]
}

@test "summary cache: an entry its module calls global has one path in every directory" {
  load_libs menu
  local a b c d
  x::summary_global() { [[ "$1" == x:all ]]; }
  FZX_ENTRY_TARGETS=(x:all x:here) FZX_ENTRY_ARGS=("" "")
  fzx::summary_path a x 0
  fzx::summary_path c x 1
  cd "$BATS_TEST_TMPDIR"
  _FZX_SUMMARY_KEYS=()
  fzx::summary_path b x 0
  fzx::summary_path d x 1
  [ "$a" = "$b" ] && [[ "$a" == "$FZX_CACHE_DIR/summary/global/x@"* ]] || false
  [ "$c" != "$d" ] && [[ "$c" != */summary/global/* ]] || false
}

@test "refresh: a global summary is not run again in another directory; the directory's own is" {
  mkdir -p "$BATS_TEST_TMPDIR/mods/mix" "$BATS_TEST_TMPDIR/mix" "$BATS_TEST_TMPDIR/elsewhere"
  cat > "$BATS_TEST_TMPDIR/mods/mix/manifest.sh" << 'EOF2'
mix::manifest() { fzx::entry mix "everywhere"; fzx::entry mix:here "this directory"; }
mix::summary() { printf '%s\n' "$1" >> "$MIX_DIR/runs"; printf 'about %s\n' "$1"; }
mix::summary_global() { [[ "$1" == mix ]]; }
EOF2
  export FZX_MODULE_PATH="$BATS_TEST_TMPDIR/mods" MIX_DIR="$BATS_TEST_TMPDIR/mix"
  menu_session
  "$FZX" _cb transform refresh > /dev/null
  [ "$(sort "$MIX_DIR/runs" | paste -sd' ')" = "mix mix:here" ]
  cd "$BATS_TEST_TMPDIR/elsewhere"
  run "$FZX" _cb transform refresh
  [ "$output" = "reload:$FZX _cb source" ]
  [ "$(sort "$MIX_DIR/runs" | paste -sd' ')" = "mix mix:here mix:here" ]
  # and the global one shows here too
  run plain_lines
  [[ "${lines[0]}" == "mix#mix|"*"about mix" ]]
}

@test "summary scope of the real modules: aws and github's account entries are global, the directory's are not" {
  load_libs menu config
  local p q
  ( fzx::menu_entries aws "$FZX_REPO/modules/aws"
    [ "$FZX_SUMMARY_TTL" -eq 3600 ] && [ "$FZX_SUMMARY_TIMEOUT" -eq 15 ] || false
    for i in "${!FZX_ENTRY_TARGETS[@]}"; do
      fzx::summary_path p aws "$i"
      [[ "$p" == */summary/global/* ]]
    done )
  ( fzx::menu_entries github "$FZX_REPO/modules/github"
    for i in "${!FZX_ENTRY_TARGETS[@]}"; do
      fzx::summary_path p github "$i"
      case "${FZX_ENTRY_TARGETS[i]}" in
        github:code | github:mine | github:starred | github:notifications) [[ "$p" == */summary/global/* ]] ;;
        *) [[ "$p" != */summary/global/* ]] ;;
      esac
    done )
  ( fzx::menu_entries history "$FZX_REPO/modules/history"
    for i in "${!FZX_ENTRY_TARGETS[@]}"; do
      fzx::summary_path q history "$i"
      if [[ "${FZX_ENTRY_TARGETS[i]}" == history:directory ]]; then [[ "$q" != */global/* ]]; else [[ "$q" == */global/* ]]; fi
    done )
}

@test "refresh: summaries are per directory" {
  fixture_modules
  menu_session
  "$FZX" _cb transform refresh > /dev/null
  cd "$BATS_TEST_TMPDIR"
  run "$FZX" _cb transform refresh
  [ "$output" = "reload:$FZX _cb source" ]
  [ "$(wc -l < "$COUNTER_FILE.summaries")" -eq 4 ]
}

@test "refresh: entries that do not apply are not summarized" {
  fixture_modules
  menu_session
  COUNTER_HIDE_TWO=1 "$FZX" _cb transform refresh > /dev/null
  [ "$(< "$COUNTER_FILE.summaries")" = counter ]
}

@test "refresh: a slow summary is cut off at FZX_SUMMARY_TIMEOUT and cached empty" {
  fixture_modules
  menu_session
  local start=$EPOCHSECONDS
  # under the 30s the summary would take, with room for a loaded machine
  COUNTER_SUMMARY_SLEEP=30 FZX_SUMMARY_TIMEOUT=1 run "$FZX" _cb transform refresh
  ((EPOCHSECONDS - start < 20))
  [ "$output" = "reload:$FZX _cb source" ]
  grep -q 'summary of counter failed or timed out' "$LOG"
  run "$FZX" _cb transform refresh
  [ -z "$output" ]
}

@test "refresh: a failing summary is cached empty and not retried within the ttl" {
  fixture_modules
  menu_session
  COUNTER_SUMMARY_FAIL=1 "$FZX" _cb transform refresh > /dev/null
  COUNTER_SUMMARY_FAIL=1 "$FZX" _cb transform refresh > /dev/null
  [ "$(wc -l < "$COUNTER_FILE.summaries")" -eq 2 ]
  run plain_lines
  [[ "${lines[0]}" =~ Counter\ in\ its\ first\ mode\ *$ ]]
}

@test "refresh: a summary that fails or times out keeps its last value, fresh again until the ttl" {
  fixture_modules
  menu_session
  "$FZX" _cb transform refresh > /dev/null
  find "$FZX_CACHE_DIR/summary" -name 'counter@*' -exec touch -d '10 minutes ago' {} +
  COUNTER_SUMMARY_FAIL=1 run "$FZX" _cb transform refresh
  # nothing new to show: no reload
  [ -z "$output" ]
  grep -q 'summary of counter failed or timed out' "$LOG"
  run plain_lines
  [[ "${lines[0]}" == *"summary of counter" ]]
  [[ "${lines[1]}" == *"summary of counter:two --x a b" ]]
  # made fresh: the next refresh does not run them again
  COUNTER_SUMMARY_FAIL=1 "$FZX" _cb transform refresh > /dev/null
  [ "$(wc -l < "$COUNTER_FILE.summaries")" -eq 4 ]
}

@test "refresh: at most FZX_SUMMARY_JOBS summaries run at once, each timed from its own start" {
  mkdir -p "$BATS_TEST_TMPDIR/mods/pool" "$BATS_TEST_TMPDIR/pool"
  cat > "$BATS_TEST_TMPDIR/mods/pool/manifest.sh" << 'EOF2'
pool::manifest() { local i; for i in 1 2 3 4 5 6 7 8; do fzx::entry "pool:m$i" "entry $i"; done; }
pool::summary() {
  touch "$POOL_DIR/run.${1#*:}"
  find "$POOL_DIR" -name 'run.*' | wc -l >> "$POOL_DIR/seen"
  sleep 1
  rm -f "$POOL_DIR/run.${1#*:}"
  printf 'done %s\n' "$1"
}
EOF2
  export FZX_MODULE_PATH="$BATS_TEST_TMPDIR/mods" POOL_DIR="$BATS_TEST_TMPDIR/pool"
  menu_session
  # eight 1s summaries two at a time take about 4s, over the 3s timeout: each is timed from when it got
  # its slot, so none is cut off
  FZX_SUMMARY_JOBS=2 FZX_SUMMARY_TIMEOUT=3 run "$FZX" _cb transform refresh
  [ "$output" = "reload:$FZX _cb source" ]
  [ "$(wc -l < "$POOL_DIR/seen")" -eq 8 ]
  [ "$(sort -n "$POOL_DIR/seen" | tail -1)" -le 2 ]
  ! grep -q 'failed or timed out' "$LOG" || false
  run plain_lines
  [ "$(printf '%s\n' "${lines[@]}" | grep -c 'done pool:m')" -eq 8 ]
}

@test "refresh: takes which entries apply from the session's listing here; elsewhere it checks itself" {
  mkdir -p "$BATS_TEST_TMPDIR/mods/probe" "$BATS_TEST_TMPDIR/probe"
  cat > "$BATS_TEST_TMPDIR/mods/probe/manifest.sh" << 'EOF2'
probe::manifest() { fzx::entry probe "one"; fzx::entry probe:two "two"; }
probe::applicable() { printf '%s\n' "$1" >> "$PROBE_DIR/applicable"; [[ "$1" != probe:two ]]; }
probe::summary() { printf '%s\n' "$1" >> "$PROBE_DIR/summaries"; printf 'about %s\n' "$1"; }
EOF2
  export FZX_MODULE_PATH="$BATS_TEST_TMPDIR/mods" PROBE_DIR="$BATS_TEST_TMPDIR/probe"
  menu_session
  # the listing checks both entries once and shows the first
  run plain_lines
  [ "${#lines[@]}" -eq 1 ] && [[ "${lines[0]}" == "probe#probe|"* ]] || false
  [ "$(wc -l < "$PROBE_DIR/applicable")" -eq 2 ]
  # the refresh after it checks nothing again and summarizes only what was shown
  run "$FZX" _cb transform refresh
  [ "$output" = "reload:$FZX _cb source" ]
  [ "$(wc -l < "$PROBE_DIR/applicable")" -eq 2 ]
  [ "$(< "$PROBE_DIR/summaries")" = probe ]
  # in another directory that listing does not hold: the refresh checks for itself
  cd "$BATS_TEST_TMPDIR"
  "$FZX" _cb transform refresh > /dev/null
  [ "$(wc -l < "$PROBE_DIR/applicable")" -eq 4 ]
  [ "$(wc -l < "$PROBE_DIR/summaries")" -eq 2 ]
}

@test "source: the reload a refresh asks for redraws the listed entries without checking them again, once" {
  mkdir -p "$BATS_TEST_TMPDIR/mods/probe" "$BATS_TEST_TMPDIR/probe"
  cat > "$BATS_TEST_TMPDIR/mods/probe/manifest.sh" << 'EOF2'
probe::manifest() { fzx::entry probe "one"; fzx::entry probe:two "two"; }
probe::applicable() { printf '%s\n' "$1" >> "$PROBE_DIR/applicable"; [[ "$1" != probe:two ]]; }
probe::summary() { printf 'about %s\n' "$1"; }
EOF2
  export FZX_MODULE_PATH="$BATS_TEST_TMPDIR/mods" PROBE_DIR="$BATS_TEST_TMPDIR/probe"
  menu_session
  run plain_lines
  [ "$(wc -l < "$PROBE_DIR/applicable")" -eq 2 ]
  run "$FZX" _cb transform refresh
  [ "$output" = "reload:$FZX _cb source" ]
  # the reload: the new summary, the same entries, no checks
  run plain_lines
  [ "${#lines[@]}" -eq 1 ] && [[ "${lines[0]}" == "probe#probe|"*"about probe" ]] || false
  [ "$(wc -l < "$PROBE_DIR/applicable")" -eq 2 ]
  [ ! -e "$FZX_SESSION_DIR/state/menu_relist" ]
  # once: the next listing (ctrl-r, a mode) checks again
  run plain_lines
  [ "$(wc -l < "$PROBE_DIR/applicable")" -eq 4 ]
  # a flag left from long ago (its reload never came) is not trusted
  fzx::state_set menu_relist "$((EPOCHSECONDS - 120))"
  run plain_lines
  [ "$(wc -l < "$PROBE_DIR/applicable")" -eq 6 ]
}

@test "source: a new menu lists what the last one here did, at once; the refresh behind it checks and redraws" {
  mkdir -p "$BATS_TEST_TMPDIR/mods/probe" "$BATS_TEST_TMPDIR/probe" "$BATS_TEST_TMPDIR/else"
  cat > "$BATS_TEST_TMPDIR/mods/probe/manifest.sh" << 'EOF2'
probe::manifest() { fzx::entry probe "one"; fzx::entry probe:two "two"; }
probe::applicable() {
  printf '%s\n' "$1" >> "$PROBE_DIR/applicable"
  [[ ! -e "$PROBE_DIR/slow" ]] || sleep 30
  [[ "$1" != probe:two || -e "$PROBE_DIR/two" ]]
}
EOF2
  export FZX_MODULE_PATH="$BATS_TEST_TMPDIR/mods" PROBE_DIR="$BATS_TEST_TMPDIR/probe"
  checks() { wc -l < "$PROBE_DIR/applicable"; }
  menu_session
  run plain_lines
  [ "${#lines[@]}" -eq 1 ]
  [ "$(checks)" -eq 2 ]
  # another menu: nothing checked before it is on screen, then checked behind it; the same: no reload
  menu_session
  run plain_lines
  [ "${#lines[@]}" -eq 1 ]
  [ "$(checks)" -eq 2 ]
  run "$FZX" _cb transform refresh
  [ -z "$output" ]
  [ "$(checks)" -eq 4 ]
  run "$FZX" _cb transform refresh
  [ "$(checks)" -eq 4 ]
  # an entry more since: the reload shows it
  touch "$PROBE_DIR/two"
  menu_session
  run plain_lines
  [ "${#lines[@]}" -eq 1 ]
  run "$FZX" _cb transform refresh
  [ "$output" = "reload:$FZX _cb source" ]
  run plain_lines
  [ "${#lines[@]}" -eq 2 ]
  [ "$(checks)" -eq 6 ]
  # ctrl-r checks
  run plain_lines
  [ "$(checks)" -eq 8 ]
  # a check over the time limit takes nothing away
  touch "$PROBE_DIR/slow"
  menu_session
  run plain_lines
  FZX_APPLICABLE_TIMEOUT=1 run "$FZX" _cb transform refresh
  [ -z "$output" ]
  grep -q 'its last entries kept' "$LOG"
  menu_session
  run plain_lines
  [ "${#lines[@]}" -eq 2 ]
  rm "$PROBE_DIR/slow"
  # another directory has its own
  cd "$BATS_TEST_TMPDIR/else"
  local n
  n="$(checks)"
  menu_session
  run plain_lines
  [ "$(checks)" -eq "$((n + 2))" ]
}

@test "refresh: stopped because the menu was left, it is no error in the log" {
  mkdir -p "$BATS_TEST_TMPDIR/mods/probe"
  cat > "$BATS_TEST_TMPDIR/mods/probe/manifest.sh" << 'EOF2'
probe::manifest() { fzx::entry probe "one"; }
probe::summary() { sleep 30; }
EOF2
  export FZX_MODULE_PATH="$BATS_TEST_TMPDIR/mods" FZX_SUMMARY_TIMEOUT=20 FZX_LOG_LEVEL=debug
  menu_session
  "$FZX" _cb transform refresh > /dev/null 3>&- &
  local pid=$! g="" i
  for ((i = 0; i < 100; i++)); do
    fzx::state_get bg_pgid g 2> /dev/null && [[ -n "$g" ]] && break
    sleep 0.1
  done
  kill -TERM -- "-$g"
  wait "$pid" || :
  grep -q 'debug cb transform refresh rc=143' "$LOG"
  ! grep -q 'error cb transform' "$LOG" || false
}

@test "refresh: one still running makes the next return at once, without a reload" {
  fixture_modules
  menu_session
  COUNTER_SUMMARY_SLEEP=60 FZX_SUMMARY_TIMEOUT=90 "$FZX" _cb transform refresh > /dev/null &
  local job=$! i start before
  # both of its summaries started (the second can follow the first by a moment), so any more are the next's;
  # up to 30s: on a loaded machine (the parallel suite at load 23) 10s was not enough
  for i in $(seq 300); do [[ "$(wc -l < "$COUNTER_FILE.summaries" 2> /dev/null)" == 2 ]] && break; sleep 0.1; done
  [ -s "$FZX_SESSION_DIR/state/bg_pgid" ]
  before="$(wc -l < "$COUNTER_FILE.summaries")"
  [ "$before" -eq 2 ]
  start=$EPOCHSECONDS
  run "$FZX" _cb transform refresh
  [ -z "$output" ]
  ((EPOCHSECONDS - start < 20))
  [ "$(wc -l < "$COUNTER_FILE.summaries")" -eq "$before" ]
  # the first is still the recorded one, and leaving stops it
  "$FZX" _cb nav escape > /dev/null
  wait "$job" || :
  [ ! -e "$FZX_SESSION_DIR/state/bg_pgid" ]
}

@test "transform: unknown name fails with 2" {
  menu_session
  run "$FZX" _cb transform bogus
  [ "$status" -eq 2 ]
}

@test "nav entry: opens the entry as a child with its mode and args" {
  menu_session
  local menu="$FZX_SESSION"
  run "$FZX" _cb nav entry 'counter#counter:two --x a\ b'
  [[ "$output" == "become:$FZX --resume "*" -m :two" ]]
  local child="${output% -m*}"
  child="${child##* }"
  [ "$(< "$FZX_RUNTIME_DIR/sessions/$child/meta/parent")" = "$menu" ]
  mapfile -d '' -t args < "$FZX_RUNTIME_DIR/sessions/$child/meta/args"
  [ "${#args[@]}" -eq 2 ] && [ "${args[1]}" = "a b" ] || false
}

@test "nav entry: entries of the same module and args share one child" {
  menu_session
  run "$FZX" _cb nav entry ps#ps
  local first="${output##* }"
  run "$FZX" _cb nav entry ps#ps:tree
  [[ "$output" == *" $first -m :tree" ]]
}

@test "nav entry: malformed, unknown and out-of-range ids fail with 2" {
  menu_session
  local id
  for id in "" counter counter#x nope#0 counter#1 counter#counter:gone; do
    run "$FZX" _cb nav entry "$id"
    [ "$status" -eq 2 ]
  done
}

@test "action-returning callbacks log what they print" {
  menu_session
  "$FZX" _cb nav entry counter#counter > /dev/null
  grep -q "actions: become:$FZX --resume " "$LOG"
}

@test "preview: the entry, its summary, the module's modes (the entry's marked) and the command it runs" {
  menu_session
  "$FZX" _cb transform refresh > /dev/null
  run "$FZX" _cb preview 'counter#counter:two --x a\ b'
  output="$(printf '%s\n' "$output" | sed 's/\x1b\[[0-9;:]*m//g')"
  mapfile -t lines <<< "$output"
  [[ "${lines[0]}" == *"counter:two" ]]
  [ "${lines[1]}" = "Counter in mode two" ]
  [ "${lines[2]}" = "summary of counter:two --x a b" ]
  [[ "$output" == *"▌ modes"* ]]
  [[ "$output" =~ ▸\ +two\ +counter\ mode\ two ]]
  [[ "$output" =~ $'\n'\ +one\ +counter\ mode\ one ]]
  [[ "$output" == *"fzx -m counter:two --x a\\ b"* ]]
  run "$FZX" _cb preview nope#0
  [ "$status" -eq 1 ]
}

@test "fzx without arguments opens the menu" {
  stub_fzf
  run "$FZX"
  [ "$status" -eq 0 ]
  local sid
  sid="$(< "$BATS_TEST_TMPDIR/fzf.session")"
  [ -n "$sid" ]
  [ "$(fzf_bind enter)" = "enter:transform:$FZX _cb nav entry {1}" ]
  [ "$(fzf_bind start)" = "start:reload:$FZX _cb load" ]
  read_fzf_args
  # the summary refresh starts once the list is in, not beside it
  [[ " ${FZF_ARGS[*]} " == *" load:+bg-transform:$FZX _cb transform refresh "* ]]
  [[ " ${FZF_ARGS[*]} " != *" start:+bg-transform:$FZX _cb transform refresh "* ]]
  [[ " ${FZF_ARGS[*]} " == *" --border-label= menu:list "* ]]
}

@test "the menu run directly lists entries but cannot open them" {
  stub_fzf
  run "$MENU_DIR/module.sh"
  [ "$status" -eq 0 ]
  [ "$(fzf_bind start)" = "start:reload:$MENU_DIR/source.sh" ]
  run fzf_bind enter
  [ "$status" -eq 1 ]
  run "$MENU_DIR/source.sh"
  [[ "$output" == *counter#counter$'\t'* ]]
}

# stats row <age_days> <event> <detail>
stat_row() {
  local now
  fzx::now_ms now
  printf '%s\tr\ts\tm\t-\t%s\t0\t-\t%s\n' "$((now - $1 * 86400000))" "$2" "$3" >> "$FZX_STATS_FILE"
}

# collected entry lines: "<id>\t<display>\t<target>\t<group>"
collected() {
  local spec id target group
  for spec in "$@"; do
    IFS=: read -r id target group <<< "$spec"
    printf '%s\tshow %s\t%s\t%s\n' "$id" "$id" "${target//+/:}" "$group"
  done
}

@test "menu_scores: launches by module and navigations by target, decaying; the menu and old rows do not count" {
  export FZX_STATS_FILE="$BATS_TEST_TMPDIR/stats.tsv" FZX_MENU_HALF_LIFE_DAYS=7 FZX_MENU_STATS_DAYS=30
  stat_row 0 start "files /tmp/x"
  stat_row 7 start "files"
  stat_row 0 nav "goto:git:log"
  stat_row 0 nav "back"
  stat_row 0 start "menu"
  stat_row 31 start "ps"
  stat_row 0 source "miss"
  run fzx::menu_scores
  [ "$status" -eq 0 ]
  # rounded to 3 decimals: the rows are stamped "now minus N days" a moment before the scores are taken,
  # and under the parallel suite that moment can show in the sixth decimal (0.999999)
  [ "$(printf '%s\n' "${lines[@]}" | sort | awk -F '\t' '{ printf "%s %.3f\n", $1, $2 }')" = "$(printf 'files 1.500\ngit:log 1.000')" ]
  rm "$FZX_STATS_FILE"
  run fzx::menu_scores
  [ -z "$output" ]
}

@test "arrange list: module order, an empty header field" {
  run fzx::_menu_arrange list < <(collected a#0:a:x b#0:b:y)
  [ "$output" = "$(printf 'a#0\tshow a#0\t\ta\nb#0\tshow b#0\t\tb')" ]
}

@test "arrange groups: recent on top, then groups in FZX_MENU_GROUPS order, others by name, most used first" {
  export FZX_STATS_FILE="$BATS_TEST_TMPDIR/stats.tsv"
  FZX_MENU_GROUPS=(sys dev) FZX_MENU_RECENT=1
  stat_row 0 start "c"
  stat_row 0 start "c"
  stat_row 0 nav "goto:b+m"
  stat_row 0 nav "goto:a:m"
  run fzx::_menu_arrange groups < <(collected a#0:a:dev a#1:a+m:dev b#0:b:zz b#1:b+n:aa c#0:c:dev d#0:d:sys)
  [ "$status" -eq 0 ]
  local ids
  ids="$(printf '%s\n' "${lines[@]}" | cut -f1 | tr '\n' ' ')"
  [ "$ids" = "@recent c#0 @sys d#0 @dev a#1 a#0 @aa b#1 @zz b#0 " ]
  [[ "${lines[0]}" == $'@recent\t\t'*"── recent"* ]]
  [[ "${lines[1]}" == $'c#0\tshow c#0\t\t'* ]]
}

@test "arrange groups: no recent header without use; FZX_MENU_RECENT=0 shows none; no group means other" {
  export FZX_STATS_FILE="$BATS_TEST_TMPDIR/stats.tsv"
  FZX_MENU_GROUPS=(dev other)
  run fzx::_menu_arrange groups < <(collected a#0:a:dev b#0:b:)
  [ "$(printf '%s\n' "${lines[@]}" | cut -f1 | tr '\n' ' ')" = "@dev a#0 @other b#0 " ]
  stat_row 0 start "a"
  FZX_MENU_RECENT=0
  run fzx::_menu_arrange groups < <(collected a#0:a:dev b#0:b:)
  [ "$(printf '%s\n' "${lines[@]}" | cut -f1 | tr '\n' ' ')" = "@dev a#0 @other b#0 " ]
}

@test "headers are shown but never match a query" {
  command -v fzf > /dev/null || skip "no fzf"
  run fzf --filter=recent --delimiter=$'\t' --with-nth=2,3 --nth=1 < <(printf '@recent\t\t── recent\nr#0\trecent dirs\t\n')
  [ "$output" = "$(printf 'r#0\trecent dirs\t')" ]
}

@test "a query ranks a match in the name over one in the description, the shortest matching name first" {
  local real
  real="$(command -v fzf)" || skip "no fzf"
  stub_fzf
  run "$FZX"
  read_fzf_args
  local -a match=()
  local a
  for a in "${FZF_ARGS[@]}"; do
    [[ "$a" == --delimiter=* || "$a" == --with-nth=* || "$a" == --nth=* || "$a" == --tiebreak=* ]] && match+=("$a")
  done
  # in menu order: a recent git mode first, an entry whose description says git, then git itself
  run "$real" --filter=git "${match[@]}" < <(printf '%s\t%-12s %-26s\t\n' \
    'g#1' 'git:log' 'Commits on this branch' 'r#0' 'repos' 'Git repositories' \
    'g#0' 'git' 'Changed files' 'g#2' 'git:branches' 'Local and remote branches')
  [ "$(printf '%s\n' "${lines[@]}" | cut -f1 | tr '\n' ' ')" = "g#0 g#1 g#2 r#0 " ]
}

@test "a header: enter moves down, the preview is empty" {
  menu_session
  run "$FZX" _cb nav entry @recent
  [ "$status" -eq 0 ]
  [ "$output" = down ]
  run "$FZX" _cb preview @recent
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "grouped, the cursor starts under the first header; not in list mode, nor over a saved place" {
  stub_fzf
  run "$FZX" --keep -m menu:groups
  [ "$(fzf_bind result-final)" = "result-final:pos(2)+unbind(result-final)" ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --with-nth=2,3 --nth=1 --tabstop=1 "* ]]
  local sid
  sid="$(< "$BATS_TEST_TMPDIR/fzf.session")"
  printf '5' > "$FZX_SESSIONS_DIR/$sid/state/pos"
  run "$FZX" --resume "$sid"
  [ "$(fzf_binds result-final)" = "result-final:pos(5)+unbind(result-final)" ]
  # list is what the menu opens in
  run "$FZX"
  [ "$status" -eq 0 ]
  [ "$(< "$BATS_TEST_TMPDIR/fzf.mode")" = list ]
  run fzf_bind result-final
  [ "$status" -eq 1 ]
}

@test "descriptions stay in their column: the modules' fit, a longer one is cut; every module has an icon" {
  local long
  long="$(grep -hoE 'fzx::entry +[^ ]+ +"[^"]*"' "$FZX_REPO"/modules/*/manifest.sh | awk -F'"' 'length($2) > 42')"
  [ -z "$long" ] || { printf 'too long for the column:\n%s\n' "$long"; return 1; }
  local m="$BATS_TEST_TMPDIR/mods/wordy"
  mkdir -p "$m"
  cat > "$m/manifest.sh" << 'EOF2'
wordy::manifest() { fzx::entry wordy "0123456789012345678901234567890123456789 and more"; }
wordy::summary() { echo STATUS; }
EOF2
  export FZX_MODULE_PATH="$BATS_TEST_TMPDIR/mods" FZX_SESSION_DIR="$BATS_TEST_TMPDIR" FZX_LOG_FILE=/dev/null
  load_libs log config menu
  run fzx::menu_lines
  [[ "$output" == *'01234567890123456789012345678901234567890…'* || "$output" == *'0123456789012345678901234567890123456789 …'* ]]
  [[ "$output" != *'and more'* ]]
  local missing="" d
  for d in "$FZX_REPO"/modules/*/; do
    [[ -f "$d/manifest.sh" ]] || continue
    grep -qE "^FZX_ICON=(\\$'|\"[^\"])" "$d/config.sh" || missing+=" ${d%/}"
  done
  [ -z "$missing" ] || { printf 'no icon:%s\n' "$missing"; return 1; }
}

@test "alt-o: to the menu in the path, however deep; else a new one under this screen; not bound in the menu" {
  stub_fzf
  run "$FZX" --keep
  local menu child grand
  menu="$(< "$BATS_TEST_TMPDIR/fzf.session")"
  run fzf_bind alt-o
  [ "$status" -eq 1 ]
  run env FZX_SESSION="$menu" "$FZX" _cb nav goto counter
  child="${output#become:$FZX --resume }" child="${child%% *}"
  run env FZX_SESSION="$child" "$FZX" _cb nav goto counter:two --x
  grand="${output#become:$FZX --resume }" grand="${grand%% *}"
  [ -n "$grand" ] && [ "$grand" != "$child" ] || false
  run env FZX_SESSION="$grand" "$FZX" _cb nav menu
  [ "$output" = "become:$FZX --resume $menu" ]
  # started outside the menu: a child menu, and alt-left comes back
  run "$FZX" --keep -m counter
  [ "$(fzf_bind alt-o)" = "alt-o:transform:$FZX _cb nav menu" ]
  local solo sub
  solo="$(< "$BATS_TEST_TMPDIR/fzf.session")"
  run env FZX_SESSION="$solo" "$FZX" _cb nav menu
  sub="${output#become:$FZX --resume }" sub="${sub%% *}"
  [ "$sub" != "$solo" ]
  [ "$(< "$FZX_SESSIONS_DIR/$sub/meta/module")" = menu ]
  [ "$(< "$FZX_SESSIONS_DIR/$sub/meta/parent")" = "$solo" ]
  # the same menu the next time
  run env FZX_SESSION="$solo" "$FZX" _cb nav menu
  [[ "$output" == "become:$FZX --resume $sub"* ]]
}

@test "alt-o is free in every module: no component row or module key takes it" {
  run grep -lE '^(action|toggle|mode|sort)[[:space:]]+[^[:space:]]+[[:space:]]+alt-o[[:space:]]' "$FZX_REPO"/modules/*/components.tsv
  [ -z "$output" ]
  run grep -lE '=alt-o([[:space:]]|$)' "$FZX_REPO"/modules/*/config.sh
  [ -z "$output" ]
}

@test "every module in the menu has a group from FZX_MENU_GROUPS" {
  local name dir group
  source "$MENU_DIR/config.sh"
  while IFS=$'\t' read -r name dir; do
    group="$(FZX_MENU_GROUP="" && source "$dir/config.sh" && printf '%s' "${FZX_MENU_GROUP:-}")"
    [[ " ${FZX_MENU_GROUPS[*]} " == *" $group "* ]] || {
      echo "$name: group '$group'"
      return 1
    }
  done < <(FZX_MODULE_PATH="$FZX_REPO/modules" fzx::menu_modules)
}

@test "alt-y copies the whole line in every module: only todos has its own, the others moved to alt-Y" {
  run grep -lE '^action[[:space:]]+[^[:space:]]+[[:space:]]+alt-y[[:space:]]' "$FZX_REPO"/modules/*/components.tsv
  [ "$output" = "$FZX_REPO/modules/todos/components.tsv" ]
  stub_fzf
  run "$FZX" -m counter
  [[ "$(fzf_bind alt-y)" == *"copy-line"* ]]
  run "$FZX"
  [[ "$(fzf_bind alt-y)" == "alt-y:transform($FZX _cb notify copy-line {+})"* ]]
  run "$FZX" -m shell:params
  [[ "$(fzf_bind alt-Y)" == *"value"* ]]
}

@test "ctrl-y reports in the footer on every screen, never reaching fzfrc's notify-send" {
  stub_fzf
  local d m missing=""
  # what a module needs to build its options where nothing it reads exists (CI has no tmux server)
  local -A needs=([capture]="--pane %0")
  for d in "$FZX_REPO"/modules/*/; do
    m="${d%/}"; m="${m##*/}"
    [[ -f "$d/module.sh" ]] || continue
    # a module that does not apply here may not start; what it binds is what is checked
    # shellcheck disable=SC2086  # the extra arguments are words
    run "$FZX" -m "$m" --dry-run ${needs[$m]:-}
    [[ "$output" == *"ctrl-y:transform($FZX _cb notify "* || "$output" == *"ctrl-y:transform("*"_cb notify "* ]] || missing+=" $m"
  done
  [ -z "$missing" ] || { printf 'not through the footer:%s\n' "$missing"; return 1; }
  run "$FZX"
  [[ "$(fzf_bind ctrl-y)" == "ctrl-y:transform($FZX _cb notify copy {+4})"* ]]
}

@test "ctrl-y in the menu copies the entry's target: both modes carry it, a group header none" {
  load_libs log config menu
  run fzx::_menu_arrange list < <(printf 'ps#1\tthe row\tps:all\tsystem\n')
  [ "$output" = $'ps#1\tthe row\t\tps:all' ]
  FZX_MENU_RECENT=0 run fzx::_menu_arrange groups < <(printf 'ps#1\tthe row\tps:all\tsystem\n')
  [ "${lines[1]}" = $'ps#1\tthe row\t\tps:all' ]
  [[ "${lines[0]}" == "@system"$'\t\t'* ]]
}

@test "the menu's yanks go to the clipboard and say so, though its action rows are off" {
  stub_fzf
  "$FZX" --keep
  local sid
  sid="$(< "$BATS_TEST_TMPDIR/fzf.session")"
  mkdir -p "$BATS_TEST_TMPDIR/clipbin"
  printf '#!/bin/sh\ncat > "%s/clip"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/clipbin/xclip"
  cp "$BATS_TEST_TMPDIR/clipbin/xclip" "$BATS_TEST_TMPDIR/clipbin/xsel"
  chmod +x "$BATS_TEST_TMPDIR/clipbin/"*
  # xclip is used only with a display (CI has none, and would fall back to tmux)
  FZX_SESSION="$sid" DISPLAY=:0 WAYLAND_DISPLAY= PATH="$BATS_TEST_TMPDIR/clipbin:$PATH" run "$FZX" _cb notify copy "ps:all"
  [ "$status" -eq 0 ]
  [[ "$output" == *change-footer* ]]
  [ "$(< "$BATS_TEST_TMPDIR/clip")" = "ps:all" ]
}

@test "icons: a mode's own icon from an associative FZX_ICON_MODES; an entry without a mode gets the module's, no error" {
  fixture_modules
  menu_session
  mkdir -p "$FZX_CONFIG_DIR/modules/counter"
  printf '%s\n' 'declare -gA FZX_ICON_MODES' 'FZX_ICON_MODES[two]=Z' 'FZX_ICON=Y' > "$FZX_CONFIG_DIR/modules/counter/config.sh"
  FZX_ICONS=nerd run plain_lines
  [[ "$(printf '%s\n' "${lines[@]}" | grep '^counter#counter:two')" == *"Z "* ]]
  [[ "$(printf '%s\n' "${lines[@]}" | grep '^counter#counter|')" == *"Y "* ]]
  ! grep -q 'bad array subscript' "$LOG" || false
}

@test "menu/actions.sh runs on its own" {
  run "$FZX_REPO/modules/menu/actions.sh" nope
  [ "$status" -eq 2 ]
  [[ "$output" == *"unknown transform: nope"* ]]
}

@test "refresh: a summary cut off takes what it started with it" {
  mkdir -p "$BATS_TEST_TMPDIR/mods/zrun"
  cat > "$BATS_TEST_TMPDIR/mods/zrun/manifest.sh" << 'EOF2'
zrun::manifest() { fzx::entry zrun "runs something"; }
zrun::summary() { sleep 4141; }
EOF2
  export FZX_MODULE_PATH="$BATS_TEST_TMPDIR/mods"
  menu_session
  FZX_SUMMARY_TIMEOUT=1 run "$FZX" _cb transform refresh
  local i
  for ((i = 0; i < 30; i++)); do pgrep -f '^sleep 4141$' > /dev/null || return 0; sleep 0.1; done
  pkill -f '^sleep 4141$'
  return 1
}

@test "preview: toggles read by the entry's mode (left out in others); the sort heading's keys from FZX_KEYS" {
  menu_session
  "$FZX" _cb transform refresh > /dev/null
  COUNTER_SCOPED=1 run "$FZX" _cb preview 'counter#counter:two --x a\ b'
  output="$(printf '%s\n' "$output" | sed 's/\x1b\[[0-9;:]*m//g')"
  [[ "$output" == *"loud"*"whisper them"* ]]
  [[ "$output" != *"shout"* && "$output" != *"only1"* && "$output" != *"two: "* ]]
  [[ "$output" == *"▌ sort (f11/f12/ctrl-_)"* ]]
  mkdir -p "$FZX_CONFIG_DIR"
  printf 'FZX_KEYS[sort_prev]=f5\nFZX_KEYS[sort_next]=f6\n' >> "$FZX_CONFIG_DIR/config.sh"
  COUNTER_SCOPED=1 run "$FZX" _cb preview 'counter#counter:two --x a\ b'
  output="$(printf '%s\n' "$output" | sed 's/\x1b\[[0-9;:]*m//g')"
  [[ "$output" == *"▌ sort (f5/f6)"* ]]
}

@test "rows: the menu's words are the targets (module:mode), not its internal ids" {
  # the fixture modules, and the menu itself (the real modules' summaries run real tools)
  mkdir -p "$BATS_TEST_TMPDIR/mm"
  ln -s "$FZX_REPO/modules/menu" "$BATS_TEST_TMPDIR/mm/menu"
  export FZX_MODULE_PATH="$BATS_TEST_DIRNAME/fixtures/modules:$BATS_TEST_TMPDIR/mm"
  run --separate-stderr "$FZX" rows menu < /dev/null
  [ "$status" -eq 0 ]
  local w
  w="$(printf '%s\n' "$output" | cut -f1)"
  [[ "$w" != *"#"* ]]
  printf '%s\n' "$w" | grep -qx 'counter:two'
}

@test "summary cache: the names are hashed in bash, no process each; other text, other hash" {
  load_libs menu
  local a b c d
  md5sum() { echo md5sum >> "$BATS_TEST_TMPDIR/forks"; command md5sum "$@"; }
  FZX_ENTRY_TARGETS=(x:one) FZX_ENTRY_ARGS=("--dir /tmp/é")
  fzx::summary_path a x 0
  [ ! -e "$BATS_TEST_TMPDIR/forks" ]
  [[ "$a" =~ /summary/[0-9a-f]{16}/x@[0-9a-f]{16}$ ]]
  fzx::_summary_hash b ab && fzx::_summary_hash c ba && fzx::_summary_hash d ab
  [ "$b" != "$c" ] && [ "$b" = "$d" ] || false
  # FNV-1a's own test vector
  fzx::_summary_hash a a
  [ "$a" = af63dc4c8601ec8c ]
}

@test "ids: what the entry opens, so a menu left open while the manifest changes opens the entry it shows" {
  menu_session
  local d="$BATS_TEST_TMPDIR/mods/shift"
  mkdir -p "$d"
  printf '#!/usr/bin/env bash\n' > "$d/module.sh" && chmod +x "$d/module.sh"
  printf 'shift::manifest() { fzx::entry shift "one"; fzx::entry shift:b "two"; }\n' > "$d/manifest.sh"
  export FZX_MODULE_PATH="$BATS_TEST_TMPDIR/mods${FZX_MODULE_PATH:+:$FZX_MODULE_PATH}"
  run "$FZX" _cb nav entry shift#shift:b
  [[ "$output" == "become:$FZX --resume "*":b" ]]
  # another entry before it
  printf 'shift::manifest() { fzx::entry shift "one"; fzx::entry shift:a "new"; fzx::entry shift:b "two"; }\n' > "$d/manifest.sh"
  run "$FZX" _cb nav entry shift#shift:b
  [[ "$output" == "become:$FZX --resume "*":b" ]]
  # gone: said, nothing else opened
  printf 'shift::manifest() { fzx::entry shift "one"; }\n' > "$d/manifest.sh"
  run "$FZX" _cb nav entry shift#shift:b
  [ "$status" -eq 2 ] && [[ "$output" != *become* ]] && grep -q 'no entry shift#shift:b' "$LOG" || false
}
