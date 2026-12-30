#!/usr/bin/env bats
# fzx:times over a stats file made by hand: the per-module table (fzx::stats_modules), the list, the preview's
# ranks, medians and advice, enter, the menu entry; and the new rows: preview (sampled, slow), ready, placement

load test_helper

FZM="$(readlink -f "$BATS_TEST_DIRNAME/../modules/fzx")"
COUNTER="$BATS_TEST_DIRNAME/fixtures/modules/counter"

setup() {
  setup_fzx
  export NO_COLOR=1 FZX_ICONS=none FZX_STATS=1 FZX_STATS_FILE="$FZX_STATE_DIR/stats.tsv"
  mkdir -p "$FZX_STATE_DIR"
  stub_fzf
}

# row <ts> <root> <module> <event> <duration> <count> <detail>
row() { printf '%s\t%s\tsid\t%s\tm\t%s\t%s\t%s\t%s\n' "$@" >> "$FZX_STATS_FILE"; }

# slowmod: 4 runs, sources 100 150 200 300 5000 ms (one slow), no cache, 3 aborts of 4, three slow previews;
# fastmod: 1 run, sources 10 20, two cache hits, previews sampled at 5 and 7
fixture() {
  local i
  for i in 1 2 3 4; do row "$((1000 + i))" "r$i" slowmod start 0 - slowmod; done
  for i in 1 2 3; do row "$((2000 + i))" "r$i" slowmod exit 4000 - "rc:130 abort"; done
  row 2004 r4 slowmod exit 1000 - "rc:0 accept"
  row 3001 r1 slowmod source 100 50000 miss
  row 3002 r2 slowmod source 200 50000 miss
  row 3003 r3 slowmod source 300 50000 miss
  row 3004 r4 slowmod source 5000 50000 miss
  row 3008 r4 slowmod source 150 50000 miss
  row 3005 r4 slowmod source 9 - fail:2
  row 3006 r4 slowmod preview 900 - slow
  row 3009 r4 slowmod preview 800 - slow
  row 3010 r4 slowmod preview 700 - slow
  row 3007 r4 slowmod ready 1500 - first
  row 4001 f1 fastmod start 0 - fastmod
  row 4002 f1 fastmod source 10 5 miss
  row 4003 f1 fastmod source 20 5 reload
  row 4004 f1 fastmod cache 1 5 session
  row 4005 f1 fastmod cache 1 5 session
  row 4006 f1 fastmod preview 5 - sample
  row 4007 f1 fastmod preview 7 - sample
  row 4008 f1 fastmod exit 500 - "rc:0 accept"
}

field() { # field <module> <name>: from fzx::stats_modules
  awk -F'\t' -v m="$1" -v k="$2" 'NR == 1 { for (i = 1; i <= NF; i++) c[$i] = i; next } $1 == m { print $(c[k]) }' \
    "$BATS_TEST_TMPDIR/table"
}

@test "stats_modules: runs, percentiles, slow, failures, cache, outcomes, previews, first rows per module" {
  fixture
  load_libs log config stats
  fzx::stats_modules > "$BATS_TEST_TMPDIR/table"
  [ "$(head -1 "$BATS_TEST_TMPDIR/table" | cut -f1-3)" = $'module\truns\tlast_ms' ]
  [ "$(field slowmod runs)" = 4 ] && [ "$(field slowmod src_n)" = 5 ] || false
  [ "$(field slowmod src_p50)" = 200 ] && [ "$(field slowmod src_p95)" = 5000 ] || false
  [ "$(field slowmod slow)" = 1 ] && [ "$(field slowmod src_fail)" = 1 ] || false
  [ "$(field slowmod abort)" = 3 ] && [ "$(field slowmod accept)" = 1 ] || false
  [ "$(field slowmod prev_slow)" = 3 ] && [ "$(field slowmod prev_n)" = 0 ] && [ "$(field slowmod prev_p50)" = - ] || false
  [ "$(field slowmod ready_p50)" = 1500 ]
  [ "$(field fastmod hits)" = 2 ] && [ "$(field fastmod misses)" = 1 ] || false
  [ "$(field fastmod prev_n)" = 2 ] && [ "$(field fastmod prev_p95)" = 7 ] || false
  [ "$(field fastmod items)" = 5 ]
  # a cutoff leaves the older rows out
  fzx::stats_modules 4000 > "$BATS_TEST_TMPDIR/table"
  [ -z "$(field slowmod runs)" ] && [ "$(field fastmod runs)" = 1 ] || false
}

@test "times source: a header, then the modules by runs: runs, last use, slow, source p50 and p95" {
  fixture
  FZX_MODE=times run "$FZM/source.sh"
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == $'\t'*"MODULE"*"RUNS"*"LAST USED"*"SLOW"*"SRC P50"*"SRC P95" ]]
  [[ "${lines[1]}" == $'slowmod\t'*"slowmod"*" 4 "*" ago "*" 1 "*"200ms"*"5.0s" ]]
  [[ "${lines[2]}" == $'fastmod\t'*"fastmod"*" 1 "*"10ms"*"20ms" ]]
  [ "${#lines[@]}" -eq 3 ]
}

@test "times preview: ranks and medians, cache hits, the advice the figures call for, the fields explained" {
  fixture
  FZX_MODE=times FZF_PREVIEW_COLUMNS=200 run "$FZM/preview.sh" slowmod
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == "slowmod  4 runs, last used "*" ago, cache policy "* ]]
  [[ "$output" == *"source p95                 5.0s  #1 of 2"* ]]
  [[ "$output" == *"cache hits                   0%  (0 of 5 loads)"* ]]
  [[ "$output" == *"failed sources                1"* ]]
  [[ "$output" == *"20% of its loads are slow"* ]]
  [[ "$output" == *"p95 is over four times its p50"* ]]
  [[ "$output" == *"1 source runs failed"* ]]
  [[ "$output" == *"previews are slow"* ]]
  [[ "$output" == *"first rows take 1500ms"* ]]
  [[ "$output" == *"the fields"*"slow: one that took 1000ms or more"* ]]
  FZX_MODE=times FZF_PREVIEW_COLUMNS=200 run "$FZM/preview.sh" fastmod
  [[ "$output" == *"cache hits                  66%  (2 of 3 loads)"* ]]
  [[ "$output" == *"advice"$'\n'"nothing stands out"* ]]
  FZX_MODE=times run "$FZM/preview.sh" nosuch
  [ "$output" = "no stats for nosuch yet" ]
}

@test "times: enter opens the module as a screen of the list; the menu entry needs stats" {
  load_libs log session
  fzx::session_create fzx "$FZM"
  fzx::state_set mode times
  run "$FZX" _cb transform open counter
  [[ "$output" == "become:$FZX --resume "* ]]
  run "$FZX" _cb transform open nosuchmodule
  [ "$output" = bell ]
  load_libs config menu
  source "$FZM/manifest.sh"
  rm -f "$FZX_STATS_FILE"
  run fzx::applicable fzx:times
  [ "$status" -eq 1 ]
  fixture
  fzx::applicable fzx:times
  run fzx::summary fzx:times
  [ "$output" = "2 modules timed, the slowest source slowmod (p95 5.0s)" ]
}

@test "recording: a placement row at start, a ready row on a screen's first load only, previews sampled or slow" {
  STUB_FZF_RUN="'$FZX' _cb load > /dev/null; '$FZX' _cb load > /dev/null" run "$FZX" -m counter
  [ "$status" -eq 0 ]
  [ "$(awk -F'\t' '$6 == "placement" { print $9 }' "$FZX_STATS_FILE")" = inline ]
  [ "$(awk -F'\t' '$6 == "ready"' "$FZX_STATS_FILE" | wc -l)" -eq 1 ]
  load_libs log session
  fzx::session_create counter "$COUNTER"
  : > "$FZX_STATS_FILE"
  # every preview sampled (1 in 1), then none sampled and every one slow (a threshold of 0)
  FZX_STATS_PREVIEW_SAMPLE=1 FZX_STATS_PREVIEW_SLOW_MS=600000 "$FZX" _cb preview 1 > /dev/null
  [ "$(awk -F'\t' '$6 == "preview" { print $9 }' "$FZX_STATS_FILE")" = sample ]
  FZX_STATS_PREVIEW_SLOW_MS=0 "$FZX" _cb preview 1 > /dev/null
  [ "$(awk -F'\t' '$6 == "preview" { print $9 }' "$FZX_STATS_FILE" | tail -1)" = slow ]
  FZX_STATS=0 FZX_STATS_PREVIEW_SAMPLE=1 "$FZX" _cb preview 1 > /dev/null
  [ "$(awk -F'\t' '$6 == "preview"' "$FZX_STATS_FILE" | wc -l)" -eq 2 ]
}

# use: slowmod switched to mode b, toggled t on, sorted by s, ran act twice (one failed), went to fastmod; fastmod
# reached from slowmod and from menu with a mode
usage() {
  fixture
  row 5001 r1 slowmod mode 0 - "a>b"
  row 5002 r1 slowmod toggle 0 - t:on
  row 5003 r1 slowmod toggle 0 - t:off
  row 5004 r1 slowmod sort 0 - "x>s"
  row 5005 r1 slowmod action 30 2 act:0
  row 5006 r1 slowmod action 30 1 act:1
  row 5007 r1 slowmod nav 0 - goto:fastmod
  row 5008 r9 menu nav 0 - goto:fastmod:other
  row 5009 r1 slowmod placement 0 - popup
}

@test "stats source: a header, then the modules by runs: runs, accepted, aborted, actions, nav, last use" {
  usage
  FZX_MODE=stats run "$FZM/source.sh"
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == $'\t'*"MODULE"*"RUNS"*"ACCEPT"*"ABORT"*"ACTIONS"*"NAV"*"LAST USED" ]]
  [[ "${lines[1]}" == $'slowmod\t'*"slowmod"*" 4 "*" 1 "*" 3 "*" 2 "*" 2 "*" ago" ]]
  [[ "${lines[2]}" == $'fastmod\t'* ]]
}

@test "stats preview: how runs end, modes, toggles, sorts, actions and failures, from and to, placements, hours" {
  usage
  FZX_MODE=stats run "$FZM/preview.sh" slowmod
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == "slowmod  4 runs started here, on 1 days" ]]
  [[ "$output" == *"runs ended"*"abort                        3   75%"* ]]
  [[ "$output" == *"modes shown"*"m "*"b "* ]]
  [[ "$output" == *"toggles turned on"$'\n'"  t                            1  100%"* ]]
  [[ "$output" == *"sorts chosen"$'\n'"  s "* ]]
  [[ "$output" == *"actions"$'\n'"  act                          2  100%"$'\n'"  act failed 1 times"* ]]
  [[ "$output" == *"went on to"$'\n'"  fastmod "* ]]
  [[ "$output" == *"placements"$'\n'"  popup "* ]]
  [[ "$output" == *"hours of the day"* ]]
  FZX_MODE=stats run "$FZM/preview.sh" fastmod
  [[ "${lines[0]}" == "fastmod  1 runs started here, on 1 days; opened 2 times from other screens" ]]
  [[ "$output" == *"reached from"*"menu "*"slowmod "* ]]
  FZX_MODE=stats run "$FZM/preview.sh" nosuch
  [ "$output" = "no use of nosuch recorded yet" ]
  load_libs log config menu
  source "$FZM/manifest.sh"
  run fzx::summary fzx:stats
  [ "$output" = "5 runs of 2 modules, the most slowmod" ]
}
