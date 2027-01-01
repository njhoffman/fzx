#!/usr/bin/env bash
# stats: append-only usage statistics, one TSV row per event, and the `fzx stats` summary.
#
# columns: ts_ms root sid module mode event duration_ms count detail
#   start   the owner launched a new tree             detail: module args
#   exit    the tree ended                            duration: whole run, sid/module/mode: where it ended,
#                                                     detail: rc:<n> <accept|nomatch|error|abort|hangup|term|rc>
#   source  the module source ran                     count: lines, detail: miss|reload|fail:<rc>
#   search  the source ran for a live search          count: lines, detail: -|fail:<rc> (a change:reload bind)
#   cache   data served from cache                    count: lines, detail: session|persistent
#   action  a module action ran                       count: items, detail: <action>:<rc>
#   mode    mode switch                               detail: <from>><to>[:restart]
#   nav     navigation                                detail: goto:<module>|back|back:none|resume|popout:<in|out>
# Callbacks do not load config, so FZX_STATS and FZX_STATS_FILE reach them through the environment.

FZX_STATS="${FZX_STATS:-1}"
FZX_STATS_FILE="${FZX_STATS_FILE:-$FZX_STATE_DIR/stats.tsv}"
export FZX_STATS FZX_STATS_FILE

# fzx::stat <event> <duration_ms> <count> <detail>; for the attached session, FZX_MODULE and FZX_MODE
fzx::stat() {
  [[ "$FZX_STATS" == 1 ]] || return 0
  local _root="" _now _detail="${4:--}"
  fzx::meta_get root _root || _root="${FZX_SESSION:--}"
  fzx::now_ms _now
  _detail="${_detail//[$'\t\n\r']/ }"
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$_now" "$_root" "${FZX_SESSION:--}" "${FZX_MODULE:--}" \
    "${FZX_MODE:--}" "$1" "${2:-0}" "${3:--}" "$_detail" >> "$FZX_STATS_FILE" 2> /dev/null
  return 0
}

# fzx::_awk_when <var>: the awk function when(seconds) -> "YYYY-MM-DD HH:MM": strftime where awk has it (gawk,
# mawk 1.3.4+, busybox, the one true awk's second edition), else date(1) once per distinct second. Chosen
# here, since an awk without strftime refuses a program that merely names it.
fzx::_awk_when() {
  if awk 'BEGIN { strftime("%Y", 0) }' > /dev/null 2>&1; then
    printf -v "$1" '%s' 'function when(s) { return strftime("%Y-%m-%d %H:%M", s) }'
  else
    # shellcheck disable=SC2016  # awk, not shell
    printf -v "$1" '%s' 'function when(s,   c, out) { if (s in whens) return whens[s]
      c = "date -d @" s " \"+%Y-%m-%d %H:%M\" 2> /dev/null"; out = "-"; c | getline out; close(c); return whens[s] = out }'
  fi
}

# fzx::stats: per module the median and 95th percentile of its runs and source loads (an fzx left open for days would
# drown a mean), and how many loads took FZX_STATS_SLOW_MS or more
# fzx::stats [--since DURATION] [--module NAME] [--raw]
fzx::stats() {
  local since="" since_s=0 module="" raw=0 cutoff=0 when
  while (($#)); do
    case "$1" in
      --since | --since=*)
        if [[ "$1" == *=* ]]; then since="${1#*=}"; else since="${2:-}" && shift; fi
        if [[ -z "$since" || "$since" == -* ]]; then
          printf 'fzx: stats: --since requires a DURATION\n' >&2
          fzx::require help
          fzx::help_page "fzx stats" >&2
          return 2
        fi
        ;;
      --module | --module=*)
        if [[ "$1" == *=* ]]; then module="${1#*=}"; else module="${2:-}" && shift; fi
        if [[ -z "$module" || "$module" == -* ]]; then
          printf 'fzx: stats: --module requires a NAME\n' >&2
          fzx::require help
          fzx::help_page "fzx stats" >&2
          return 2
        fi
        ;;
      --raw) raw=1 ;;
      *)
        printf 'fzx: stats: unknown switch or word: %s\n' "$1" >&2
        fzx::require help
        fzx::help_page "fzx stats" >&2
        return 2
        ;;
    esac
    shift
  done
  if [[ -n "$since" ]]; then
    fzx::parse_duration "$since" since_s || fzx::die 2 "invalid --since: $since (e.g. 90s, 5m, 2h, 7d)"
    cutoff=$(((EPOCHSECONDS - since_s) * 1000))
  fi
  if [[ ! -s "$FZX_STATS_FILE" ]]; then
    printf 'no stats recorded yet (%s)\n' "$FZX_STATS_FILE"
    return 0
  fi

  # one that is installed, or was when it was recorded
  if [[ -n "$module" ]] && ! fzx::module_find "$module" > /dev/null &&
    ! awk -F'\t' -v m="$module" '$4 == m { f = 1; exit } END { exit !f }' "$FZX_STATS_FILE"; then
    fzx::die 2 "stats: no such module: $module"
  fi

  if ((raw)); then
    printf 'ts_ms\troot\tsid\tmodule\tmode\tevent\tduration_ms\tcount\tdetail\n'
    awk -F'\t' -v cutoff="$cutoff" -v module="$module" \
      '$1 >= cutoff && (module == "" || $4 == module)' "$FZX_STATS_FILE"
    return 0
  fi

  fzx::_awk_when when
  awk -F'\t' -v cutoff="$cutoff" -v module="$module" -v slowms="${FZX_STATS_SLOW_MS:-1000}" "$when"'
    function dur(ms) {
      if (ms < 1000) return sprintf("%dms", ms)
      if (ms < 60000) return sprintf("%.1fs", ms / 1000)
      if (ms < 3600000) return sprintf("%dm%02ds", ms / 60000, (ms % 60000) / 1000)
      return sprintf("%dh%02dm", ms / 3600000, (ms % 3600000) / 60000)
    }
    function avg(sum, n) { return n ? sum / n : 0 }
    # the p-th quantile (nearest rank) of a[m, 1..n]
    function quant(a, m, n, p,   v, i, j, t, gap, r) {
      for (i = 1; i <= n; i++) v[i] = a[m, i] + 0
      for (gap = int(n / 2); gap > 0; gap = int(gap / 2))
        for (i = gap + 1; i <= n; i++) { t = v[i]; for (j = i - gap; j > 0 && v[j] > t; j -= gap) v[j + gap] = v[j]; v[j + gap] = t }
      r = int(p * n); if (r < p * n) r++
      return v[r < 1 ? 1 : r]
    }
    $1 < cutoff || (module != "" && $4 != module) { next }
    {
      m = $4; seen[m] = 1
      if ($1 > last[m]) last[m] = $1
    }
    $6 == "start"  { runs[m]++ }
    # an exit is credited to the module the tree started in
    $6 == "exit"   { rm = startmod[$2] != "" ? startmod[$2] : m
                     exits[rm]++; tdur[rm, exits[rm]] = $7
                     split($9, ex, " "); k = ex[2] == "hangup" || ex[2] == "term" ? "abort" : ex[2]; kind[rm, k]++ }
    $6 == "start"  { startmod[$2] = m }
    $6 == "source" && $9 !~ /^fail/ { src[m]++; sdur[m, src[m]] = $7; if ($7 >= slowms) slow[m]++
                                      if ($8 != "-") { isum[m] += $8; in_[m]++ }
                                      if ($9 == "miss") miss[m]++ }
    $6 == "source" && $9 ~ /^fail/  { fail[m]++ }
    $6 == "cache"  { hit[m]++ }
    $6 == "action" { act[m]++ }
    $6 == "mode" || $6 == "nav" { nav[m]++ }
    END {
      n = 0
      for (m in seen) order[++n] = m
      # most runs first, then name
      for (i = 2; i <= n; i++) for (j = i; j > 1; j--) {
        a = order[j - 1]; b = order[j]
        if (runs[b] > runs[a] || (runs[b] == runs[a] && b < a)) { order[j - 1] = b; order[j] = a } else break
      }
      fmt = "%-12s %5s  %-16s  %-15s  %-22s  %5s  %6s  %6s  %-15s  %7s  %4s\n"
      printf fmt, "MODULE", "RUNS", "LAST USED", "RUN p50/p95", "SOURCE n p50/p95", "SLOW", "ITEMS", "CACHE", "ACCEPT/ABORT", "ACTIONS", "NAV"
      for (i = 1; i <= n; i++) {
        m = order[i]
        loads = hit[m] + miss[m]
        printf fmt, m, runs[m] + 0, when(int(last[m] / 1000)),
          exits[m] ? dur(quant(tdur, m, exits[m], 0.5)) "/" dur(quant(tdur, m, exits[m], 0.95)) : "-",
          src[m] ? sprintf("%d %s/%s", src[m], dur(quant(sdur, m, src[m], 0.5)), dur(quant(sdur, m, src[m], 0.95))) (fail[m] ? sprintf(" (%d failed)", fail[m]) : "") : (fail[m] ? sprintf("0 (%d failed)", fail[m]) : "-"),
          src[m] ? slow[m] + 0 : "-",
          in_[m] ? sprintf("%d", avg(isum[m], in_[m])) : "-",
          loads ? sprintf("%d%%", 100 * hit[m] / loads) : "-",
          exits[m] ? sprintf("%d/%d", kind[m, "accept"], kind[m, "abort"]) : "-",
          act[m] + 0, nav[m] + 0
      }
    }' "$FZX_STATS_FILE"
}

# fzx::stats_modules [cutoff ms]: one tab-separated row per module, for fzx:times and fzx:stats, with a header row.
# Durations in ms, "-" where there is nothing to measure. Runs, run durations and outcomes go to the module a tree
# started in (as in fzx stats); the rest to the module where it happened. Previews: the sampled and slow rows
# (percentiles from the samples only, prev_slow counts the slow ones).
FZX_STATS_MODULE_FIELDS=(module runs last_ms run_p50 run_p95 src_n src_p50 src_p95 src_fail slow items hits misses
  accept abort actions act_p50 act_p95 nav prev_n prev_p50 prev_p95 prev_slow ready_n ready_p50 ready_p95
  search_n search_p50 search_p95)
fzx::stats_modules() {
  local cutoff="${1:-0}"
  [[ -s "$FZX_STATS_FILE" ]] || return 0
  awk -F'\t' -v OFS='\t' -v cutoff="$cutoff" -v slowms="${FZX_STATS_SLOW_MS:-1000}" -v head="${FZX_STATS_MODULE_FIELDS[*]}" '
    function quant(a, m, n, p,   v, i, j, t, gap, r) {
      if (!n) return "-"
      for (i = 1; i <= n; i++) v[i] = a[m, i] + 0
      for (gap = int(n / 2); gap > 0; gap = int(gap / 2))
        for (i = gap + 1; i <= n; i++) { t = v[i]; for (j = i - gap; j > 0 && v[j] > t; j -= gap) v[j + gap] = v[j]; v[j + gap] = t }
      r = int(p * n); if (r < p * n) r++
      return v[r < 1 ? 1 : r]
    }
    function z(x) { return x == "" ? 0 : x }
    $1 < cutoff || $4 == "" || $4 == "-" { next }
    { m = $4; seen[m] = 1; if ($1 > last[m]) last[m] = $1 }
    $6 == "start"  { runs[m]++; startmod[$2] = m }
    $6 == "exit"   { rm = startmod[$2] != "" ? startmod[$2] : m; seen[rm] = 1
                     ex_n[rm]++; ex[rm, ex_n[rm]] = $7
                     split($9, e, " "); k = e[2] == "hangup" || e[2] == "term" ? "abort" : e[2]; kind[rm, k]++ }
    $6 == "source" && $9 !~ /^fail/ { src[m]++; sd[m, src[m]] = $7; if ($7 >= slowms) slow[m]++
                                      if ($8 != "-") { isum[m] += $8; in_[m]++ }
                                      if ($9 == "miss") miss[m]++ }
    $6 == "source" && $9 ~ /^fail/  { fail[m]++ }
    $6 == "cache"  { hit[m]++ }
    $6 == "action" { act[m]++; ad[m, act[m]] = $7 }
    $6 == "mode" || $6 == "nav" { nav[m]++ }
    $6 == "preview" && $9 == "sample" { pv[m]++; pd[m, pv[m]] = $7 }
    $6 == "preview" && $9 == "slow" { pslow[m]++ }
    $6 == "ready"  { rd[m]++; rdd[m, rd[m]] = $7 }
    $6 == "search" && $9 !~ /^fail/ { se[m]++; sed_[m, se[m]] = $7 }
    END {
      gsub(/ /, "\t", head); print head
      for (m in seen)
        print m, z(runs[m]), z(last[m]), quant(ex, m, ex_n[m], 0.5), quant(ex, m, ex_n[m], 0.95),
          z(src[m]), quant(sd, m, src[m], 0.5), quant(sd, m, src[m], 0.95), z(fail[m]), z(slow[m]),
          in_[m] ? int(isum[m] / in_[m]) : "-", z(hit[m]), z(miss[m]), z(kind[m, "accept"]), z(kind[m, "abort"]),
          z(act[m]), quant(ad, m, act[m], 0.5), quant(ad, m, act[m], 0.95), z(nav[m]),
          z(pv[m]), quant(pd, m, pv[m], 0.5), quant(pd, m, pv[m], 0.95), z(pslow[m]),
          z(rd[m]), quant(rdd, m, rd[m], 0.5), quant(rdd, m, rd[m], 0.95),
          z(se[m]), quant(sed_, m, se[m], 0.5), quant(sed_, m, se[m], 0.95)
    }' "$FZX_STATS_FILE"
}

# keep the stats file bounded: once it exceeds 1 MiB, drop rows older than FZX_STATS_MAX_AGE_DAYS. Writers
# append with >> (fzx::stat opens the file per row), so the file is renamed aside first: rows appended while it
# is filtered start a new file, which fzx::_stats_install folds back in. Only a row written through a descriptor
# opened before the rename and written after the filter read it can be lost.
fzx::stats_prune() {
  local size cutoff old="$FZX_STATS_FILE.old.$BASHPID" tmp="$FZX_STATS_FILE.$BASHPID"
  [[ -f "$FZX_STATS_FILE" ]] || return 0
  size="$(stat -c %s -- "$FZX_STATS_FILE")" || return 0
  ((size > 1048576)) || return 0
  cutoff=$(((EPOCHSECONDS - ${FZX_STATS_MAX_AGE_DAYS:-90} * 86400) * 1000))
  mv -f -- "$FZX_STATS_FILE" "$old" || return 0
  # (variables, not $BASHPID in the redirection: that would expand in the forked awk)
  if awk -F'\t' -v cutoff="$cutoff" '$1 >= cutoff' "$old" > "$tmp"; then
    rm -f -- "$old"
    fzx::_stats_install "$tmp"
    fzx::log info "stats: pruned rows older than ${FZX_STATS_MAX_AGE_DAYS:-90} days"
  else
    rm -f -- "$tmp"
    fzx::_stats_install "$old"
  fi
}

# fzx::_stats_install <file>: <file> becomes the stats file, followed by any rows written to a new stats file
# meanwhile. ln never replaces an existing file, so a stats file made since is taken, appended and retried.
fzx::_stats_install() {
  local got="$FZX_STATS_FILE.got.$BASHPID"
  until ln -- "$1" "$FZX_STATS_FILE" 2> /dev/null; do
    if [[ -e "$FZX_STATS_FILE" ]]; then
      mv -f -- "$FZX_STATS_FILE" "$got" 2> /dev/null || continue
      cat -- "$got" >> "$1"
      rm -f -- "$got"
    else
      # ln itself fails here (no hard links on this filesystem): replace, as before
      mv -f -- "$1" "$FZX_STATS_FILE"
      return
    fi
  done
  rm -f -- "$1"
}
