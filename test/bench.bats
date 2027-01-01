#!/usr/bin/env bats
# fzx bench: cold timed runs of a module's rows and first preview into bench.tsv, the targets a bare run picks, the
# report, the prune, and fzx:times showing a module's latest run

load test_helper

FZM="$(readlink -f "$BATS_TEST_DIRNAME/../modules/fzx")"

setup() {
  setup_fzx
  export NO_COLOR=1 FZX_ICONS=none
  BENCH="$FZX_STATE_DIR/bench.tsv"
}

@test "bench: rows and previews timed per target into bench.tsv; a target that fails is counted" {
  # (a module whose source fails, on the user's module path)
  mkdir -p "$FZX_CONFIG_DIR/modules/failing"
  export FZX_MODULE_PATH="$FZX_CONFIG_DIR/modules:$FZX_MODULE_PATH"
  printf '# failing: fails.\nfailing::source() { return 4; }\n' > "$FZX_CONFIG_DIR/modules/failing/module.sh"
  echo FZX_WORD_NTH=1 > "$FZX_CONFIG_DIR/modules/failing/config.sh"
  # colors: rows and previews that stay put (ps's busiest rows are short-lived under a loaded suite); a generous
  # limit for a loaded machine
  export FZX_BENCH_TIMEOUT=120
  run "$FZX" bench --runs 2 colors failing
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "${lines[0]}" == "colors "*"rows "*" ms ("*" rows)  preview "*" ms" ]]
  [[ "${lines[1]}" == "failing "*"rows failed (rc "*")" ]]
  [[ "${lines[2]}" == "2 targets timed, 1 failed, 0 not completion lists, load "* ]]
  [ "$(awk -F'\t' '$5 == "colors" && $6 == "rows" && $8 == 0' "$BENCH" | wc -l)" -eq 2 ]
  [ "$(awk -F'\t' '$5 == "colors" && $6 == "preview" && $8 == 0' "$BENCH" | wc -l)" -eq 2 ]
  [ "$(awk -F'\t' '$5 == "colors" { print $3; exit }' "$BENCH")" = "$(< "$FZX_REPO/VERSION")" ]
  run "$FZX" bench --runs 0 colors
  [ "$status" -eq 2 ]
  # a name that is no module: nothing is timed or recorded
  run "$FZX" bench colors nosuchmodule
  [ "$status" -eq 2 ]
  [[ "$output" == *"no such module: nosuchmodule"* ]]
  ! grep -q nosuchmodule "$BENCH" || false
  run "$FZX" bench --bogus
  [ "$status" -eq 2 ]
}

@test "bench targets: the menu entries that apply here, less FZX_BENCH_NAMED_ONLY" {
  load_libs log config session stats bench
  fzx::config_load
  local t
  targets() { mapfile -t t < <(untraced; fzx::bench_targets t && printf '%s\n' "${t[@]}"); }
  targets
  [[ " ${t[*]} " == *" ps "* && " ${t[*]} " == *" counter "* ]]
  [[ " ${t[*]} " != *" aws"* && " ${t[*]} " != *" github"* && " ${t[*]} " != *" fzx:"* ]]
  FZX_BENCH_NAMED_ONLY=(counter)
  targets
  [[ " ${t[*]} " != *" counter "* && " ${t[*]} " == *" ps "* ]]
}

@test "report: each target's latest run, its medians, failures shown; prune keeps the latest runs past 512 KiB" {
  mkdir -p "$FZX_STATE_DIR"
  printf '1\t1\t0.1.0\t1.0\tps\trows\t500\t0\t10\n' > "$BENCH"
  printf '2\t2\t0.2.0\t1.0\tps\trows\t%s\t0\t12\n' 100 300 200 >> "$BENCH"
  printf '2\t2\t0.2.0\t1.0\tps\tpreview\t%s\t0\t-\n' 40 60 >> "$BENCH"
  printf '3\t3\t0.2.0\t1.0\tgit\trows\t9\t0\t3\n3\t3\t0.2.0\t1.0\tgit\tpreview\t20\t1\t-\n' >> "$BENCH"
  printf '4\t4\t0.2.0\t1.0\tnope\trows\t5\t2\t-\n' >> "$BENCH"
  # an earlier counter run's failed preview; the latest has no preview attempt: no rc carried over
  printf '5\t5\t0.2.0\t1.0\tcounter\tpreview\t7\t3\t-\n6\t6\t0.2.0\t1.0\tcounter\trows\t4\t0\t2\n' >> "$BENCH"
  load_libs log config stats bench
  run fzx::bench_table
  [ "${lines[0]}" = $'counter\t6\t4\t-\t2\t0\t0.2.0\t1.0' ]
  [ "${lines[2]}" = $'nope\t4\t-\t-\t-\t2\t0.2.0\t1.0' ]
  [ "${lines[3]}" = $'ps\t2\t200\t40\t12\t0\t0.2.0\t1.0' ]
  [ "${lines[1]}" = $'git\t3\t9\trc 1\t3\t0\t0.2.0\t1.0' ]
  run "$FZX" bench --report
  [[ "${lines[0]}" == "TARGET "*"ROWS"*"PREVIEW"* ]]
  [[ "${lines[1]}" == "ps "*"200ms"*"40ms"*"12 0.2.0"* ]]
  [[ "$output" == *"git "*"9ms"*"rc 1"* && "$output" == *"nope "*"rc 2"* ]]
  run "$FZX" bench --report git
  [ "${#lines[@]}" -eq 2 ]
  # prune: nothing below the size; past it, each target's latest FZX_BENCH_KEEP runs
  fzx::bench_prune
  [ "$(wc -l < "$BENCH")" -eq 11 ]
  awk 'BEGIN { for (i = 10; i < 30000; i++) printf "%d\t%d\t0.2.0\t1.0\tps\trows\t1\t0\t1\n", i, i }' >> "$BENCH"
  FZX_BENCH_KEEP=2 fzx::bench_prune
  [ "$(awk -F'\t' '$5 == "ps"' "$BENCH" | wc -l)" -eq 2 ]
  [ "$(awk -F'\t' '$5 == "git"' "$BENCH" | wc -l)" -eq 2 ]
}

@test "times preview: the module's latest benchmark under its figures" {
  mkdir -p "$FZX_STATE_DIR"
  export FZX_STATS_FILE="$FZX_STATE_DIR/stats.tsv"
  printf '1\tr\tsid\tps\tuser\tstart\t0\t-\tps\n1\tr\tsid\tps\tuser\tsource\t50\t9\tmiss\n' > "$FZX_STATS_FILE"
  printf '2\t2\t0.2.0\t1.0\tps:all\trows\t1500\t0\t300\n2\t2\t0.2.0\t1.0\tps:all\tpreview\t80\t0\t-\n' > "$BENCH"
  FZX_MODE=times run "$FZM/preview.sh" ps
  [[ "$output" == *"benchmark (fzx bench: cold, a new process each)"$'\n'"ps:all                     1.5s  300 rows, preview 80ms, "* ]]
}

@test "bench: a preview is timed from the listing's rows: the source runs once per listing, not again per preview" {
  export COUNTER_FILE="$BATS_TEST_TMPDIR/count" COUNTER_QUIET=1 FZX_BENCH_TIMEOUT=60
  # the counter's rows as completion words
  mkdir -p "$FZX_CONFIG_DIR/modules/counter"
  echo 'FZX_WORD_NTH=1' > "$FZX_CONFIG_DIR/modules/counter/config.sh"
  run "$FZX" bench --runs 2 counter
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "${lines[0]}" == "counter "*"rows "*"preview "*" ms" ]]
  [ "$(< "$COUNTER_FILE")" -eq 2 ]
  # a mode a completion cannot list (no words) is no failure
  echo 'FZX_WORD_NTH=none' > "$FZX_CONFIG_DIR/modules/counter/config.sh"
  run "$FZX" bench --runs 1 counter
  [ "${lines[0]}" = "counter                  not a completion list" ]
  [[ "${lines[1]}" == "1 targets timed, 0 failed, 1 not completion lists, load "* ]]
  run "$FZX" bench --report counter
  [[ "${lines[1]}" == "counter "*" n/a "* ]]
}

@test "bench: every run starts from an empty cache, and the persistent one is left alone" {
  local m="$FZX_CONFIG_DIR/modules/caching"
  mkdir -p "$m" "$FZX_CACHE_DIR/keep"
  export FZX_MODULE_PATH="$FZX_CONFIG_DIR/modules:$FZX_MODULE_PATH"
  : > "$FZX_CACHE_DIR/keep/me"
  cat > "$m/module.sh" << EOF
# caching: keeps a file.
caching::source() {
  [[ -e "\$FZX_CACHE_DIR/warm" ]] && echo warm >> "$BATS_TEST_TMPDIR/seen"
  : > "\$FZX_CACHE_DIR/warm"
  echo row
}
EOF
  echo FZX_WORD_NTH=1 > "$m/config.sh"
  run "$FZX" bench --runs 3 caching
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == "caching "*"(1 rows)"* ]] || { echo "$output"; false; }
  [ ! -e "$BATS_TEST_TMPDIR/seen" ]
  [ -e "$FZX_CACHE_DIR/keep/me" ] && [ ! -e "$FZX_CACHE_DIR/warm" ] || false
}
