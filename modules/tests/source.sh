#!/usr/bin/env bash
# tests source: the test runs test-progress keeps (`test-progress list --tsv`: path project id kind result passed
# failed skipped planned elapsed started host command), as "id<TAB>display<TAB>line<TAB>state". id is the run's
# directory, or for a failing test the directory, \x1f and the test's number; line is PROJECT/ID (a failure:
# with its number, name and telling line); state running, passed, failed or aborted.
# Modes: runs (active first, then newest), projects (each one's latest run), failures (the failing tests of each
# project's latest run, from its events.jsonl), flaky (tests that passed in some of a project's last
# FZX_TESTS_FLAKY_RUNS runs and failed in others), timeline (newest first, the day on its first run).
# Toggles: active (running only), failed (failed or aborted only), here (runs whose root is this repository's).
# While a run is going, a watcher reloads the list every FZX_TESTS_INTERVAL seconds (tests::watch_start).

# tests::cmd: the test-progress command, or fails when it is not installed
tests::cmd() {
  local c="${FZX_TESTS_CMD:-test-progress}"
  command -v "$c" > /dev/null || return 1
  printf '%s' "$c"
}

# tests::start <run dir> <jq filter>: a field of the run's start record (the first line of events.jsonl)
tests::start() {
  command head -n1 -- "$1/events.jsonl" 2> /dev/null | command jq -r "$2 // empty" 2> /dev/null
}

# tests::roots <run dirs...>: "dir<TAB>root" per run, from the first line of each events.jsonl only
tests::roots() {
  local d files=()
  for d; do [[ -f "$d/events.jsonl" ]] && files+=("$d/events.jsonl"); done
  ((${#files[@]})) || return 0
  command awk 'FNR == 1 { f = FILENAME; sub(/\/events\.jsonl$/, "", f); print f "\t" $0; nextfile }' "${files[@]}" |
    command jq -rR 'index("\t") as $i | [.[:$i], ((.[$i + 1:] | fromjson? // {}) | .root // "")] | @tsv'
}

# tests::_kept_file <kind> <run dir> <fn> <var>: a file holding fn's output for a run: kept under
# FZX_CACHE_DIR/tests/KIND once the run has ended (a finished run's events do not change), else a temporary one
# (fzx::mktemp) read this time only. Named from the run's path: no fork for a run already kept
tests::_kept_file() {
  local _kind="$1" _dir="$2" _fn="$3" _file _tmp
  _file="$FZX_CACHE_DIR/tests/$_kind/${_dir//\//%}"
  if [[ -f "$_file" && "$_file" -nt "$_dir/events.jsonl" ]]; then
    printf -v "$4" '%s' "$_file"
    return 0
  fi
  if command grep -q '"t": *"end"' <<< "$(command tail -n 1 -- "$_dir/events.jsonl" 2> /dev/null)" &&
    mkdir -p -- "${_file%/*}" 2> /dev/null; then
    local _tmp
    fzx::mktemp _tmp || return 1
    "$_fn" "$_dir" > "$_tmp" && mv -f -- "$_tmp" "$_file"
    printf -v "$4" '%s' "$_file"
    return 0
  fi
  fzx::mktemp _tmp
  "$_fn" "$_dir" > "$_tmp"
  printf -v "$4" '%s' "$_tmp"
}

# tests::_kept <kind> <run dir> <fn>: fn's output for a run, through tests::_kept_file
tests::_kept() {
  local _f
  tests::_kept_file "$@" _f
  command cat -- "$_f"
}

# tests::failures <run dir>: "n<TAB>name<TAB>telling line" per failing test of the run: the first message line
# that is not bats' "(in test file ...)" location
tests::failures() {
  # (a line cut short, of a run that was stopped, is passed by)
  command jq -nrR '
    [inputs | fromjson?] | (map(select(.t == "message")) | group_by(.n) | map({key: (.[0].n | tostring), value: [.[].text]}) | from_entries) as $m
    | .[] | select(.t == "result" and .status == "fail")
    | ([($m[.n | tostring] // [])[] | select(test("^\\s*\\(in test file") | not) | select(test("\\S"))] | first // "") as $tell
    | [(.n | tostring), .name, ($tell | sub("^\\s+"; ""))] | @tsv' -- "$1/events.jsonl" 2> /dev/null
}

# tests::_outcomes <run dir>: "status<TAB>n<TAB>file<TAB>name" per passed or failed test, and "start|end<TAB>load"
tests::_outcomes() {
  command awk '/^\{"t": "(start|result|end)"/' "$1/events.jsonl" 2> /dev/null |
    command jq -rR 'fromjson? // empty
      | if .t == "result" then select(.status == "pass" or .status == "fail") | [.status, (.n | tostring), (.file // ""), .name]
        else select(.load != null) | [.t, (.load | tostring), "", ""] end | @tsv'
}

# tests::flaky <run dirs, newest first>: "dir<TAB>n<TAB>name<TAB>counts" per test of these runs (one project's) that
# passed in some and failed in others, the most often failed first: dir and n its latest failure's, the counts with
# the load of the runs it failed in and of those it passed in
tests::flaky() {
  local d f files=()
  for d; do
    tests::_kept_file outcomes "$d" tests::_outcomes f
    files+=("$f")
  done
  ((${#files[@]})) || return 0
  # each run's outcomes after its place in the list (1: the newest)
  command awk 'BEGIN { for (k = 1; k < ARGC; k++) at[ARGV[k]] = k } { print at[FILENAME] "\t" $0 }' "${files[@]}" |
    command awk -F'\t' '
      $2 == "start" || $2 == "end" { if ($3 + 0 > load[$1]) load[$1] = $3 + 0; next }
      { k = $4 "\t" $5; if (!(k in name)) { name[k] = $5; order[++n] = k } runs[k] = runs[k] " " $1 ":" ($2 == "fail") }
      $2 == "fail" { fails[k]++; if (!(k in last) || $1 < last[k]) { last[k] = $1; num[k] = $3 } }
      $2 == "pass" { passes[k]++ }
      function mean(k, want,  a, i, c, p, s, m) { m = split(runs[k], a, " "); for (i = 1; i <= m; i++) { split(a[i], p, ":"); if (p[2] == want && (p[1] in load)) { s += load[p[1]]; c++ } } return c ? sprintf("%.0f", s / c) : "" }
      END { for (i = 1; i <= n; i++) { k = order[i]; if (!fails[k] || !passes[k]) continue
        lf = mean(k, 1); lp = mean(k, 0)
        printf "%d\t%d\t%s\t%s\tfailed %d of %d%s\n", fails[k], last[k], num[k], name[k], fails[k], fails[k] + passes[k],
          (lf != "" && lp != "" ? ", load " lf " (passed: " lp ")" : "") } }' |
    LC_ALL=C sort -t$'\t' -k1,1nr -k2,2n | while IFS=$'\t' read -r _ i d; do printf '%s\t%s\n' "${!i}" "$d"; done
}

# tests::_none <here>: what an empty list says, by mode (and the here toggle's project)
tests::_none() {
  local what
  case "${FZX_MODE:-runs}" in
    failures) what="no run with failures" ;;
    flaky) what="no flaky tests" ;;
    *) what="no test runs" ;;
  esac
  printf '%s%s' "$what" "${1:+ in $(fzx::tilde "$1") (the here toggle)}"
}

tests::source() {
  local cmd list here="" roots="" runs=() active=0 p failures=""
  cmd="$(tests::cmd)" || { printf 'tests: test-progress is not installed (FZX_TESTS_CMD)\n' >&2; return 2; }
  list="$("$cmd" list --tsv -n "${FZX_TESTS_RUNS:-400}" 2> /dev/null)"
  [[ $'\n'"$list" == *$'\t'running$'\t'* ]] && active=1
  # flaky and failures read finished runs: nothing to follow
  [[ "${FZX_MODE:-runs}" == flaky || "${FZX_MODE:-runs}" == failures ]] && active=0
  tests::watch_start "$active"
  if [[ " ${FZX_TOGGLES:-} " == *" here "* ]]; then
    here="$(command git rev-parse --show-toplevel 2> /dev/null)" || here="$PWD"
    mapfile -t runs < <(cut -f1 <<< "$list")
    roots="$(tests::roots "${runs[@]}")"
  fi
  # failures: each project's latest run that has failures, its tests and its lint apart (here's projects only,
  # with the toggle)
  if [[ "${FZX_MODE:-runs}" == failures ]]; then
    while IFS=$'\t' read -r p; do
      [[ -n "$p" ]] || continue
      failures+="$(tests::_kept failures "$p" tests::failures | command awk -v p="$p" '{ print p "\t" $0 }')"$'\n'
    done < <(command awk -F'\t' -v here="$here" -v roots="$roots" '
      BEGIN { n = split(roots, rl, "\n"); for (i = 1; i <= n; i++) { split(rl[i], f, "\t"); root[f[1]] = f[2] } }
      { k = $2 SUBSEP ($4 == "lint") }
      (k in seen) { next }
      { seen[k] = 1 }
      here != "" && root[$1] != here { next }
      $7 > 0 { print $1 }' <<< "$list")
  fi
  # flaky: over each project's latest test runs (not its lint runs), read when one of them has failures
  if [[ "${FZX_MODE:-runs}" == flaky ]]; then
    local dirs=()
    while IFS=$'\t' read -r _ p; do
      IFS=$'\x1f' read -ra dirs <<< "$p"
      failures+="$(tests::flaky "${dirs[@]}")"$'\n'
    done < <(command awk -F'\t' -v max="${FZX_TESTS_FLAKY_RUNS:-20}" -v here="$here" -v roots="$roots" '
      BEGIN { n = split(roots, rl, "\n"); for (i = 1; i <= n; i++) { split(rl[i], f, "\t"); root[f[1]] = f[2] } }
      here != "" && root[$1] != here { next }
      $4 == "lint" || $5 == "running" || c[$2] >= max { next }
      { c[$2]++; dirs[$2] = dirs[$2] (dirs[$2] == "" ? "" : "\037") $1; failed[$2] += $7; if (c[$2] == 1) order[++np] = $2 }
      END { for (i = 1; i <= np; i++) if (failed[order[i]] && c[order[i]] > 1) print order[i] "\t" dirs[order[i]] }' <<< "$list")
  fi
  local r=$'\e[0m' d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m"
  local cr=$'\e['"${FZX_COLORS[tests_running]:-38;5;221}m" cp=$'\e['"${FZX_COLORS[tests_passed]:-38;5;114}m"
  local cf=$'\e['"${FZX_COLORS[tests_failed]:-38;5;203}m" ca=$'\e['"${FZX_COLORS[tests_aborted]:-38;5;244}m"
  local cj=$'\e['"${FZX_COLORS[tests_project]:-1;38;5;111}m"
  [[ -n "${NO_COLOR:+x}" ]] && r="" d="" cr="" cp="" cf="" ca="" cj=""
  # the timeline's times, one line per row of the list
  local whens=""
  [[ "${FZX_MODE:-runs}" == timeline ]] &&
    whens="$(awk -F'\t' '{ print "@" int($11) }' <<< "$list" | LC_ALL=C date -f - $'+%a %m-%d\t%H:%M' 2> /dev/null)"
  LC_ALL=C command awk -F'\t' -v mode="${FZX_MODE:-runs}" -v toggles=" ${FZX_TOGGLES:-} " -v here="$here" \
    -v roots="$roots" -v whens="$whens" -v failures=<(printf %s "$failures") -v now="${TESTS_NOW:-$(date +%s)}" \
    -v r="$r" -v d="$d" -v cr="$cr" -v cp="$cp" -v cf="$cf" -v ca="$ca" -v cj="$cj" '
    function state(res) { return res == "running" ? "running" : res == "passed" ? "passed" : res == "aborted" ? "aborted" : "failed" }
    function mark(s) { return s == "running" ? cr "●" r : s == "passed" ? cp "✓" r : s == "aborted" ? ca "⊘" r : cf "✗" r }
    function dur(s,  h, m) { s = int(s); h = int(s / 3600); m = int(s % 3600 / 60); s = s % 60
      return h ? sprintf("%d:%02d:%02d", h, m, s) : sprintf("%d:%02d", m, s) }
    function ago(t,  s) { s = now - t; if (s < 60) return "now"; if (s < 3600) return int(s / 60) "m"
      if (s < 86400) return int(s / 3600) "h"; return int(s / 86400) "d" }
    # done/planned while running; passed/total after (for bun the plan is the count of the run before)
    function counts(i,  done, c) { done = P[i] + F[i] + S[i]
      c = (St[i] == "running" ? done "/" N[i] : P[i] "/" (done > N[i] ? done : N[i]))
      if (F[i] > 0) c = c " " cf "✗" F[i] r
      if (S[i] > 0) c = c " " d "⊘" S[i] r
      return c }
    function plain(s) { gsub(/\033\[[0-9;]*m/, "", s); return s }
    # columns on screen: no colors, and ✗ ⊘ one column each (bytes are counted: LC_ALL=C)
    function vlen(s) { s = plain(s); gsub("✗|⊘", "x", s); return length(s) }
    BEGIN {
      split(whens, whenl, "\n")
      n = split(roots, rl, "\n"); for (i = 1; i <= n; i++) { split(rl[i], f, "\t"); root[f[1]] = f[2] }
      # read from a file: one argument holds 128 KB at most
      while ((getline line < failures) > 0) if (line != "") fl[++nf] = line
    }
    NF < 11 { next }
    {
      s = state($5)
      # the newest run of a project, and its newest lint apart: a clean lint does not hide failing tests
      if (mode == "projects" || mode == "failures") { k = $2 SUBSEP ($4 == "lint"); if (k in seen) next; seen[k] = 1 }
      if (here != "" && root[$1] != here) next
      if (index(toggles, " active ") && s != "running") next
      if (index(toggles, " failed ") && s != "failed" && s != "aborted") next
      c = ++rows; D[c] = $1; J[c] = $2; I[c] = $3; K[c] = $4; St[c] = s; P[c] = $6; F[c] = $7; S[c] = $8; N[c] = $9
      E[c] = $10; T[c] = $11; W[c] = whenl[NR]; keep[$1] = c
      if (length($2) > wj) wj = length($2)
      if (length($4) > wk) wk = length($4)
    }
    END {
      if (mode == "failures" || mode == "flaky") {
        for (i = 1; i <= nf; i++) {
          if (split(fl[i], f, "\t") < 3 || !(f[1] in keep)) continue
          c = keep[f[1]]
          # @tsv writes a backslash twice
          gsub(/\\\\/, "\\", f[3]); gsub(/\\\\/, "\\", f[4])
          printf "%s\037%s\t%s %s%-*s%s  %s%s\t%s/%s #%s %s%s\t%s\n", f[1], f[2], cf "✗" r, cj, wj, J[c], r, f[3],
            (f[4] == "" ? "" : "  " d f[4] r), J[c], I[c], f[2], f[3], (f[4] == "" ? "" : ": " f[4]), St[c]
        }
        exit
      }
      # the counts padded to the widest, the durations right-aligned, so the columns after them line up
      wc = 0; wd = 0
      for (i = 1; i <= rows; i++) {
        if ((v = vlen(counts(i))) > wc) wc = v
        if ((v = length(dur(E[i]))) > wd) wd = v
      }
      # runs: the active ones first, each part newest first as listed
      for (pass = 1; pass <= 2; pass++) for (i = 1; i <= rows; i++) {
        if (mode == "runs" && (pass == 1) != (St[i] == "running")) continue
        if (mode != "runs" && pass == 2) continue
        day = ""
        if (mode == "timeline") {
          split(W[i], w, "\t")
          day = (w[1] == lastday ? sprintf("%-9s", "") : w[1]) "  " w[2] "  "; lastday = w[1]
          when = ""
        } else when = "  " d ago(T[i]) r
        printf "%s\t%s%s %s%-*s%s  %s%-*s%s  %s  %s%s%s%s\t%s/%s\t%s\n", D[i], (day == "" ? "" : d day r), mark(St[i]),
          cj, wj, J[i], r, d, wk, K[i], r, counts(i) sprintf("%*s", wc - vlen(counts(i)), ""), d, sprintf("%*s", wd, dur(E[i])), r,
          when, J[i], I[i], St[i]
      }
    }' <<< "$list" | fzx::glyphs_plain 2 | fzx::or_note 1 "$(tests::_none "$here")"
  # the watcher waits for this before its next interval (tests::watch)
  [[ -n "${FZX_SESSION_DIR:-}" && -d "$FZX_SESSION_DIR/state" ]] && : > "$FZX_SESSION_DIR/state/tests_loaded"
  return 0
}

# tests::watch_start <active>: in a session, while a run is going (active 1), the watcher that reloads the list
# (tests::watch) in a process group of its own recorded in state/bg_pgid, which leaving the screen ends
# (fzx::bg_stop); with none going (0) any watcher is stopped, so an idle list costs nothing
tests::watch_start() {
  [[ -n "${FZX_SESSION_DIR:-}" && -d "$FZX_SESSION_DIR/state" ]] || return 0
  fzx::require session
  if [[ "$1" != 1 ]]; then
    fzx::bg_stop "$FZX_SESSION_DIR"
    return 0
  fi
  fzx::bg_alive "$FZX_SESSION_DIR" && return 0
  setsid "$FZX_BIN" _cb transform watch < /dev/null > /dev/null 2>&1 &
  printf '%s' "$!" > "$FZX_SESSION_DIR/state/bg_pgid"
  # out of the job table: a bare wait in a subshell of this one would spin on it (bash 5.3)
  disown
}

# tests::watch <fzf socket>: until the socket goes, FZX_TESTS_INTERVAL seconds after the last reload ended a
# reload-sync (the old rows stay until the new ones are in) that keeps the focused run (--id-nth=1): a source
# slower than the interval does not pile reloads up. The load that finds nothing running stops this watcher
tests::watch() {
  local sock="$1" act mark="$FZX_SESSION_DIR/state/tests_posted" done="$FZX_SESSION_DIR/state/tests_loaded" i
  fzx::require opts
  act="track-current+reload-sync($(fzx::cb source))"
  while [[ -S "$sock" ]]; do
    sleep "${FZX_TESTS_INTERVAL:-2}"
    : > "$mark"
    command curl -s -m 2 --unix-socket "$sock" -X POST http://localhost --data-binary "$act" > /dev/null 2>&1 || break
    # until that reload is in (a minute at most: fzf may have dropped it)
    for ((i = 0; i < 600; i++)); do
      [[ -S "$sock" ]] || return 0
      [[ "$done" -nt "$mark" ]] && break
      sleep 0.1
    done
  done
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" tests
  tests::source "$@"
}
