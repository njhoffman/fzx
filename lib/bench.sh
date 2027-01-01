#!/usr/bin/env bash
# bench: timed runs of modules, apart from the stats of real use. Each target's rows are listed cold, the way a
# shell completion lists them (`fzx rows`, a new process each time: config, the module's source, the parsing), then
# the first row's preview drawn (`fzx preview-item`, from those rows: its time leaves the listing out). Results go
# to $FZX_STATE_DIR/bench.tsv:
#   ts_ms  run_id  version  load1  target  kind(rows|preview)  ms  rc  count(rows listed, - for previews)
# fzx:times shows a module's latest run of them.

FZX_BENCH_FILE="${FZX_BENCH_FILE:-$FZX_STATE_DIR/bench.tsv}"

# fzx::bench_targets <var>: what a bare `fzx bench` times: every module's menu entries that apply here, less the
# modules in FZX_BENCH_NAMED_ONLY (the network, a password prompt, side effects, fzx's own screens)
fzx::bench_targets() {
  local -n __bt="$1"
  local _d _dir _m _skip=" ${FZX_BENCH_NAMED_ONLY[*]} " _path=()
  local -A _seen=()
  __bt=()
  fzx::require menu
  IFS=: read -r -a _path <<< "$FZX_MODULE_PATH"
  for _d in "${_path[@]}"; do
    for _dir in "$_d"/*/; do
      _dir="${_dir%/}" _m="${_dir##*/}"
      [[ -z "${_seen[$_m]:-}" && -f "$_dir/module.sh" && -f "$_dir/manifest.sh" ]] || continue
      _seen[$_m]=1
      [[ "$_skip" == *" $_m "* ]] && continue
      # its entries that apply here, as the menu would list them (in a subshell: each manifest sets globals)
      mapfile -t -O "${#__bt[@]}" __bt < <(
        fzx::menu_entries "$_m" "$_dir" 2> /dev/null || exit 0
        for i in "${!FZX_ENTRY_TARGETS[@]}"; do
          [[ -z "${FZX_ENTRY_ARGS[i]}" ]] || continue
          if declare -F "$_m::applicable" > /dev/null; then
            "$_m::applicable" "${FZX_ENTRY_TARGETS[i]}" > /dev/null 2>&1 || continue
          fi
          printf '%s\n' "${FZX_ENTRY_TARGETS[i]}"
        done
      )
    done
  done
}

# fzx::_bench_time <var ms> <var rc> <out file> <command...>: one run under FZX_BENCH_TIMEOUT seconds
fzx::_bench_time() {
  local -n __ms="$1" __rc="$2"
  local _out="$3" _t0 _t1
  shift 3
  _t0="${EPOCHREALTIME/./}"
  timeout -k 2 "${FZX_BENCH_TIMEOUT:-20}" "$@" > "$_out" 2> /dev/null < /dev/null
  __rc=$?
  _t1="${EPOCHREALTIME/./}"
  __ms=$(((_t1 - _t0) / 1000))
}

# fzx::bench [--runs N] [--report] [TARGET...]: time the targets (default: fzx::bench_targets) N times each (3);
# --report prints the latest run of each target instead
fzx::bench() {
  local runs=3 report=0 targets=() t
  while (($#)); do
    case "$1" in
      --runs) runs="${2:-}" && shift ;;
      --runs=*) runs="${1#*=}" ;;
      --report) report=1 ;;
      -h | --help)
        fzx::require help
        fzx::help_page "fzx bench"
        return 0
        ;;
      -*)
        printf 'fzx: bench: unknown switch: %s\n' "$1" >&2
        fzx::require help
        fzx::help_page "fzx bench" >&2
        return 2
        ;;
      *) targets+=("$1") ;;
    esac
    shift
  done
  [[ "$runs" =~ ^[1-9][0-9]*$ ]] || fzx::die 2 "bench: --runs takes a count: $runs"
  if ((report)); then
    fzx::bench_report "${targets[@]}"
    return
  fi
  for t in "${targets[@]}"; do
    fzx::module_find "${t%%:*}" > /dev/null || fzx::die 2 "bench: no such module: $t"
  done
  ((${#targets[@]})) || fzx::bench_targets targets
  ((${#targets[@]})) || fzx::die 1 "bench: nothing to time here"
  local id version load ms rc i rows_ms=() prev_ms=() count n=0 failed=0 unlisted=0 tmp
  fzx::now_ms id
  version="$(< "$FZX_ROOT/VERSION")"
  read -r load _ < /proc/loadavg 2> /dev/null || load=-
  mkdir -p -- "${FZX_BENCH_FILE%/*}"
  local raw
  fzx::mktemp tmp
  fzx::mktemp raw
  # cold: a cache of its own, emptied before every run (the persistent one would serve every run after the first)
  local cold
  fzx::mktemp cold -d || fzx::die 1 "bench: cannot make a directory under $FZX_CACHE_DIR"
  trap 'rm -rf -- "$tmp" "$raw" "$cold"' RETURN
  # the rows' raw lines kept for the previews, which then time the preview alone, not a second listing
  local -x _FZX_BENCH_RAW="$raw"
  local rrc words=() w prc
  for t in "${targets[@]}"; do
    rows_ms=() prev_ms=() words=() count=- rrc=0 prc=-
    : > "$raw"
    for ((i = 0; i < runs; i++)); do
      rm -rf -- "${cold:?}"/* && FZX_CACHE_DIR="$cold" fzx::_bench_time ms rc "$tmp" "$FZX_ROOT/bin/fzx" rows "$t"
      if ((rc == 0)); then
        count="$(awk -F'\t' '$1 != "" { n++ } END { print n + 0 }' "$tmp")"
        # the words of the listing whose rows the previews read: the last one
        mapfile -t words < <(awk -F'\t' '$1 != "" { print $1; if (++n == 3) exit }' "$tmp")
      fi
      printf '%s\t%s\t%s\t%s\t%s\trows\t%s\t%s\t%s\n' "$((id + i))" "$id" "$version" "$load" "$t" "$ms" "$rc" "$count" >> "$FZX_BENCH_FILE"
      rows_ms+=("$ms")
      ((rc == 0)) || { rrc="$rc" && break; }
    done
    # the first row whose preview draws (an item can go between the listing and the preview: ps's own process)
    for w in "${words[@]}"; do
      rm -rf -- "${cold:?}"/* && FZX_CACHE_DIR="$cold" fzx::_bench_time ms prc "$tmp" "$FZX_ROOT/bin/fzx" preview-item "$t" "$w"
      ((prc == 0)) && break
    done
    if [[ "$prc" == 0 ]]; then
      prev_ms=("$ms")
      for ((i = 1; i < runs; i++)); do
        rm -rf -- "${cold:?}"/* && FZX_CACHE_DIR="$cold" fzx::_bench_time ms prc "$tmp" "$FZX_ROOT/bin/fzx" preview-item "$t" "$w"
        ((prc == 0)) || break
        prev_ms+=("$ms")
      done
      for i in "${!prev_ms[@]}"; do
        printf '%s\t%s\t%s\t%s\t%s\tpreview\t%s\t0\t-\n' "$((id + i))" "$id" "$version" "$load" "$t" "${prev_ms[i]}" >> "$FZX_BENCH_FILE"
      done
    fi
    [[ "$prc" =~ ^[1-9] ]] &&
      printf '%s\t%s\t%s\t%s\t%s\tpreview\t%s\t%s\t-\n' "$id" "$id" "$version" "$load" "$t" "$ms" "$prc" >> "$FZX_BENCH_FILE"
    n=$((n + 1))
    # 3: not a list a completion takes (fzx rows), which is no failure
    if ((rrc == 3)); then
      unlisted=$((unlisted + 1))
      printf '%-24s not a completion list\n' "$t"
      continue
    fi
    ((rrc == 0)) || failed=$((failed + 1))
    if ((rrc)); then
      printf '%-24s rows failed (rc %s)\n' "$t" "$rrc"
    else
      printf '%-24s rows %s ms (%s rows)' "$t" "${rows_ms[*]}" "$count"
      if ((${#prev_ms[@]})); then printf '  preview %s ms' "${prev_ms[*]}"
      elif [[ "$prc" != - ]]; then printf '  preview failed (rc %s)' "$prc"; fi
      printf '\n'
    fi
  done
  printf '%d targets timed, %d failed, %d not completion lists, load %s; fzx bench --report, or fzx -m fzx:times\n' \
    "$n" "$failed" "$unlisted" "$load"
}

# fzx::bench_table: the latest run of each target, tab-separated: target, when (ms), rows median, preview median
# ("rc N" when no preview drew), rows listed, rc of the rows (0 when it listed), version, load
fzx::bench_table() {
  [[ -s "$FZX_BENCH_FILE" ]] || return 0
  awk -F'\t' -v OFS='\t' '
    function med(s,   a, n, i, j, t) {
      n = split(s, a, " "); if (!n) return "-"
      for (i = 2; i <= n; i++) for (j = i; j > 1 && a[j - 1] + 0 > a[j] + 0; j--) { t = a[j]; a[j] = a[j - 1]; a[j - 1] = t }
      return a[int((n + 1) / 2)]
    }
    # a target timed again starts over: its latest run only
    $2 != run[$5] { run[$5] = $2; rows[$5] = ""; prev[$5] = ""; prc[$5] = ""; rc[$5] = 0; cnt[$5] = "-"; ts[$5] = $2; ver[$5] = $3; ld[$5] = $4 }
    $6 == "rows" { if ($8 == 0) rows[$5] = rows[$5] " " $7; else rc[$5] = $8; if ($9 != "-") cnt[$5] = $9 }
    $6 == "preview" && $8 == 0 { prev[$5] = prev[$5] " " $7 }
    $6 == "preview" && $8 != 0 { prc[$5] = $8 }
    END { for (t in run) print t, ts[t], med(rows[t]), prev[t] == "" && prc[t] ? "rc " prc[t] : med(prev[t]), cnt[t], rc[t], ver[t], ld[t] }' "$FZX_BENCH_FILE" | sort
}

# fzx::bench_report [TARGET...]: fzx::bench_table as a table, slowest rows first
fzx::bench_report() {
  local when
  [[ -s "$FZX_BENCH_FILE" ]] || { printf 'no benchmarks yet: fzx bench\n'; return 0; }
  fzx::require stats
  fzx::_awk_when when
  fzx::bench_table | awk -F'\t' -v want=" $* " "$when"'
    want != "  " && index(want, " " $1 " ") == 0 { next }
    { print }' | sort -t$'\t' -k3,3nr | awk -F'\t' "$when"'
    BEGIN { printf "%-24s %-16s %8s %8s %7s %-9s %5s\n", "TARGET", "WHEN", "ROWS", "PREVIEW", "LISTED", "VERSION", "LOAD" }
    { printf "%-24s %-16s %8s %8s %7s %-9s %5s\n", $1, when(int($2 / 1000)), $6 == 0 ? $3 "ms" : $6 == 3 ? "n/a" : "rc " $6, $4 == "-" || $4 ~ /^rc/ ? $4 : $4 "ms", $5, $7, $8 }'
}

# fzx::bench_prune: past 512 KiB, keep each target's latest FZX_BENCH_KEEP (5) runs (fzx gc)
fzx::bench_prune() {
  local tmp size
  [[ -s "$FZX_BENCH_FILE" ]] || return 0
  size="$(stat -c %s -- "$FZX_BENCH_FILE" 2> /dev/null)" || return 0
  ((size > 524288)) || return 0
  fzx::mktemp tmp || return 1
  awk -F'\t' -v keep="${FZX_BENCH_KEEP:-5}" '
    NR == FNR { if (!seen[$5, $2]++) { n[$5]++; order[$5, n[$5]] = $2 } next }
    { k = 0; for (i = n[$5]; i > 0 && i > n[$5] - keep; i--) if (order[$5, i] == $2) k = 1 }
    k' "$FZX_BENCH_FILE" "$FZX_BENCH_FILE" > "$tmp" && mv -f -- "$tmp" "$FZX_BENCH_FILE"
  rm -f -- "$tmp"
}
