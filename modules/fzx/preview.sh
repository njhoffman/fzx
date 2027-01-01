#!/usr/bin/env bash
# fzx preview. history: the entry's screen (module, mode, arguments, directory), when it was left, how it was shown
# (placement, layout, preview), its toggles, sort, scope and query, the item under the cursor and the selection

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# fzx::preview <entry | module (times, stats)>
fzx::preview() {
  [[ "${FZX_MODE:-history}" == times ]] && { fzx::_fm_preview_times "${1:-}"; return; }
  [[ "${FZX_MODE:-history}" == stats ]] && { fzx::_fm_preview_stats "${1:-}"; return; }
  local e="${1:-}" dir v now at=0 ago f n=0 line item i=0 max=40
  local b=$'\e[1m' d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m'
  [[ -n "${NO_COLOR:+x}" ]] && b="" d="" r=""
  [[ -n "$e" && "$e" != */* ]] || return 0
  fzx::require snapshot
  dir="$FZX_SNAPSHOT_DIR/$e"
  [[ -f "$dir/module" ]] || { printf 'history entry %s is gone\n' "$e"; return 0; }
  row() { [[ -n "$2" ]] && printf '%s%-10s%s %s\n' "$d" "$1" "$r" "$2"; }
  v=""; fzx::snap_target "$e" v
  printf '%s%s%s\n' "$b" "$v" "$r"
  printf '%senter opens it again here, cursor and selection put back%s\n\n' "$d" "$r"
  if [[ -s "$dir/args" ]]; then
    local a=()
    mapfile -d '' -t a < "$dir/args"
    row args "${a[*]}"
  fi
  v=""; fzx::_kv_get "$dir/cwd" v || :; row directory "$(fzx::tilde "$v")"
  [[ -n "$v" && ! -d "$v" ]] && printf '%s           (gone)%s\n' "$d" "$r"
  fzx::_kv_get "$dir/at" at || :
  fzx::now_ms now
  fzx::_fm_ago "$at" "$now" ago
  row left "$ago ago ($(date -d "@$((at / 1000))" '+%F %R' 2> /dev/null))"
  v=""; fzx::_kv_get "$dir/q" v || :; row query "$v"
  for f in toggles sort scope layout placement preview_hidden; do
    v=""; fzx::_kv_get "$dir/state/$f" v || :
    [[ "$f" == placement && -z "$v" ]] && v=inline
    [[ "$f" == preview_hidden && -n "$v" ]] && { [[ "$v" == 1 ]] && v=hidden || v=shown; f=preview; }
    row "$f" "$v"
  done
  # a module's own view state (git_view, man_view, files_grep_term, ...)
  for f in "$dir"/state/*; do
    [[ -f "$f" ]] || continue
    case "${f##*/}" in mode | toggles | sort | scope | layout | placement | preview_hidden | query | popup_geometry) continue ;; esac
    v=""; fzx::_kv_get "$f" v || :
    row "${f##*/}" "$v"
  done
  if [[ -s "$dir/cur" ]]; then
    IFS= read -r line < "$dir/cur" || :
    fzx::_fm_item "$line" item
    printf '\n%scursor%s\n  %s\n' "$d" "$r" "$item"
  fi
  fzx::_kv_get "$dir/n" n || n=0
  if [[ "$n" =~ ^[1-9][0-9]*$ && -s "$dir/sel" ]]; then
    printf '\n%sselected (%s)%s\n' "$d" "$n" "$r"
    while IFS= read -r line && ((i < max)); do
      fzx::_fm_item "$line" item
      printf '  %s\n' "$item"
      i=$((i + 1))
    done < "$dir/sel"
    ((n > max)) && printf '  %s... %s more%s\n' "$d" "$((n - max))" "$r"
  fi
  printf '\n%sentry %s (fzx --resume %s)%s\n' "$d" "$e" "$e" "$r"
}

# fzx::_fm_persist <module> <var>: the module's FZX_PERSIST, read from its config.sh (and the user's), else the default
fzx::_fm_persist() {
  local _dir _v="" _f _l
  _dir="$(fzx::module_find "$1" 2> /dev/null)" || _dir=""
  for _f in ${_dir:+"$_dir/config.sh"} "$FZX_CONFIG_DIR/modules/$1/config.sh"; do
    [[ -f "$_f" ]] || continue
    _l="$(awk '/^FZX_PERSIST=/ { v = $0; sub(/^FZX_PERSIST="?/, "", v); sub(/".*$/, "", v); print v }' "$_f" | tail -n 1)"
    [[ -n "$_l" ]] && _v="$_l"
  done
  printf -v "$2" '%s' "${_v:-${FZX_PERSIST:-session}}"
}

# times: the module's figures beside its rank among the modules that have one and their median, what the fields
# mean, and what stands out, with advice
# shellcheck disable=SC2031  # f[runs] is a key, not the runs source.sh sets in a pipeline
fzx::_fm_preview_times() {
  local m="$1" table now persist k v rank of med
  local b=$'\e[1m' d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" w=$'\e['"${FZX_COLORS[notify_fail]:-38;5;203}m" r=$'\e[0m'
  [[ -n "${NO_COLOR:+x}" ]] && b="" d="" w="" r=""
  table="${FZX_SESSION_DIR:+$FZX_SESSION_DIR/times.tsv}"
  if [[ -z "$table" || ! -s "$table" ]]; then
    fzx::mktemp table
    trap 'rm -f -- "$table"' RETURN
    fzx::_fm_table "$table"
  fi
  local -A f=() rk=() n=() md=()
  # every field of the module, with its rank (1: the most, or the slowest) and the median of the modules that have it
  while IFS=$'\t' read -r k v rank of med; do
    f[$k]="$v" rk[$k]="$rank" n[$k]="$of" md[$k]="$med"
  done < <(awk -F'\t' -v m="$m" '
    NR == 1 { for (i = 1; i <= NF; i++) name[i] = $i; nf = NF; next }
    { for (i = 2; i <= nf; i++) if ($i != "-" && !($i == 0 && name[i] ~ /p50|p95|^items/)) { c[i]++; val[i, c[i]] = $i + 0 } }
    $1 == m { for (i = 2; i <= nf; i++) mine[i] = $i; found = 1 }
    END {
      if (!found) exit 1
      for (i = 2; i <= nf; i++) {
        k = 0; for (j = 1; j <= c[i]; j++) if (val[i, j] > mine[i] + 0) k++
        # median
        for (j = 1; j <= c[i]; j++) v[j] = val[i, j]
        for (j = 2; j <= c[i]; j++) for (l = j; l > 1 && v[l - 1] > v[l]; l--) { t = v[l]; v[l] = v[l - 1]; v[l - 1] = t }
        med = c[i] ? v[int((c[i] + 1) / 2)] : "-"
        printf "%s\t%s\t%s\t%s\t%s\n", name[i], mine[i], mine[i] == "-" ? "-" : k + 1, c[i] + 0, med
      }
    }' "$table")
  [[ -n "${f[runs]:-}" ]] || { printf 'no stats for %s yet\n' "$m"; return 0; }
  fzx::now_ms now
  fzx::_fm_persist "$m" persist
  local ago
  fzx::_fm_ago "${f[last_ms]}" "$now" ago
  printf '%s%s%s  %s runs, last used %s ago, cache policy %s\n\n' "$b" "$m" "$r" "${f[runs]}" "$ago" "$persist"
  printf '%s%-20s %10s  %-10s %10s%s\n' "$d" "" "this" "rank" "median" "$r"
  # trow <field> <label> <ms|n|%>: a figure, its rank of the modules that have one, the median
  trow() {
    local k="$1" lbl="$2" u="$3" _x="${f[$1]:-}" _mm="${md[$1]:-}"
    [[ -n "$_x" && "$_x" != - ]] || return 0
    [[ "$_x" == 0 ]] && { printf '%-20s %10s\n' "$lbl" 0; return 0; }
    if [[ "$u" == ms ]]; then fzx::_fm_dur "$_x" _x; fzx::_fm_dur "$_mm" _mm; fi
    printf '%-20s %10s  %-10s %10s\n' "$lbl" "$_x" "#${rk[$k]} of ${n[$k]}" "$_mm"
  }
  trow runs runs n
  trow run_p50 "run p50" ms
  trow run_p95 "run p95" ms
  trow src_n "source loads" n
  trow src_p50 "source p50" ms
  trow src_p95 "source p95" ms
  trow slow "slow loads" n
  trow items "items (average)" n
  trow ready_p50 "first rows p50" ms
  trow ready_p95 "first rows p95" ms
  trow prev_p50 "preview p50" ms
  trow prev_p95 "preview p95" ms
  trow prev_slow "slow previews" n
  trow act_p50 "action p50" ms
  trow search_p50 "search p50" ms
  local loads=$((f[hits] + f[misses])) hitpct=- accept="${f[accept]}" abort="${f[abort]}"
  ((loads > 0)) && hitpct="$((100 * f[hits] / loads))%"
  printf '%-20s %10s  %s\n' "cache hits" "$hitpct" "$d(${f[hits]} of $loads loads)$r"
  printf '%-20s %10s\n' "accept / abort" "$accept / $abort"
  printf '%-20s %10s\n' "actions, nav" "${f[actions]}, ${f[nav]}"
  ((f[src_fail] > 0)) && printf '%s%-20s %10s%s\n' "$w" "failed sources" "${f[src_fail]}" "$r"

  # the latest benchmark of its targets (fzx bench), apart from real use
  local bench
  fzx::require bench
  bench="$(fzx::bench_table | awk -F'\t' -v m="$m" '{ t = $1; sub(/:.*/, "", t) } t == m')"
  if [[ -n "$bench" ]]; then
    local when bt bts brows bprev bcnt brc
    printf '\n%sbenchmark%s %s(fzx bench: cold, a new process each)%s\n' "$b" "$r" "$d" "$r"
    while IFS=$'\t' read -r bt bts brows bprev bcnt brc _ _; do
      fzx::_fm_ago "$bts" "$now" when
      if [[ "$brc" != 0 ]]; then
        printf '%-20s %10s  %s\n' "$bt" "rc $brc" "$d$when ago$r"
      else
        fzx::_fm_dur "$brows" brows
        [[ "$bprev" =~ ^[0-9]+$ ]] && fzx::_fm_dur "$bprev" bprev
        printf '%-20s %10s  %s%s rows, preview %s, %s ago%s\n' "$bt" "$brows" "$d" "$bcnt" "$bprev" "$when" "$r"
      fi
    done <<< "$bench"
  fi

  # what stands out
  local adv=() slowpct=0 slowms="${FZX_STATS_SLOW_MS:-1000}"
  ((f[src_n] > 0)) && slowpct=$((100 * f[slow] / f[src_n]))
  if ((f[src_n] >= 5 && slowpct >= 20)); then
    if [[ "$persist" == none ]]; then
      adv+=("$slowpct% of its loads are slow and it caches nothing (FZX_PERSIST=none): a persistent cache (cache:TTL) would show the last list at once and refresh it behind, or the source could stream its first rows sooner")
    elif ((loads > 0 && 100 * f[hits] / loads < 30)); then
      adv+=("$slowpct% of its loads are slow and few are served from the cache: a longer TTL in FZX_PERSIST, or a cache key that changes less (arguments, directory), would serve more of them")
    else
      adv+=("$slowpct% of its loads are slow: the source itself is the cost; cache what it computes per item (as git's and files' sources do), or narrow what it lists by default")
    fi
  fi
  if [[ "${f[src_p50]}" =~ ^[0-9]+$ && "${f[src_p95]}" =~ ^[0-9]+$ ]] && ((f[src_p50] > 0 && f[src_p95] > 4 * f[src_p50] && f[src_p95] >= slowms)); then
    adv+=("its p95 is over four times its p50: the slow loads are outliers (a cold disk cache, the network, a busy machine), which a cached list refreshed behind the screen hides")
  fi
  ((f[src_fail] > 0)) && adv+=("${f[src_fail]} source runs failed: fzx debug tail, or the log (FZX_LOG_LEVEL=debug), shows why")
  if [[ "${f[prev_p95]}" =~ ^[0-9]+$ ]] && ((f[prev_p95] >= ${FZX_STATS_PREVIEW_SLOW_MS:-300})) || ((f[prev_slow] >= 3)); then
    adv+=("previews are slow (p95 ${f[prev_p95]}ms, ${f[prev_slow]} slow): they run on every cursor move; cache their output per item, or move work they repeat into the source")
  fi
  [[ "${f[ready_p50]}" =~ ^[0-9]+$ ]] && ((f[ready_p50] >= slowms)) &&
    adv+=("its first rows take ${f[ready_p50]}ms (p50) from the start: fzf waits for the whole first load; a cache, or a source that prints its cheap rows first, makes it feel quicker")
  [[ "${f[items]}" =~ ^[0-9]+$ ]] && ((f[items] >= 20000)) &&
    adv+=("its lists average ${f[items]} items: a narrower default mode or scope would load and search faster")
  ((f[runs] >= 10 && 100 * abort >= 70 * (accept + abort) && accept + abort > 0)) &&
    adv+=("most runs end without a choice ($abort of $((accept + abort))): if that is not browsing on purpose, a different start mode or sort may put what you want first")
  printf '\n%sadvice%s\n' "$b" "$r"
  if ((${#adv[@]})); then
    for v in "${adv[@]}"; do printf '%s\n' "$v" | fold -s -w "$((${FZF_PREVIEW_COLUMNS:-80} - 2))" | sed '1s/^/- /; 2,$s/^/  /'; done
  else
    printf 'nothing stands out\n'
  fi

  printf '\n%sthe fields%s\n' "$b" "$r"
  printf '%s\n' "runs: launches that started here (fzx -m, the menu counts its own); run p50/p95: how long they stayed open." \
    "source: a load the cache did not serve (or a hard reload); slow: one that took ${slowms}ms or more (FZX_STATS_SLOW_MS)." \
    "cache hits: loads served from the session's or the persistent cache; low means most opens run the source again (FZX_PERSIST none, a short TTL, or arguments that change), high means repeat opens are cheap." \
    "first rows: from a screen's start to its first load done. preview: one in ${FZX_STATS_PREVIEW_SAMPLE:-5} previews is timed, every one over ${FZX_STATS_PREVIEW_SLOW_MS:-300}ms counted slow." \
    "rank: 1 is the most (or the slowest) of the modules that have the figure; median: theirs." |
    fold -s -w "${FZF_PREVIEW_COLUMNS:-80}" | sed "s/^/$d/; s/\$/$r/"
}

# stats: how the module is used: how runs end, the modes, toggles, sorts and actions chosen, where it is reached from
# and goes to, the placements it opens in, and the hours and days it is used
fzx::_fm_preview_stats() {
  local m="$1" when
  local b=$'\e[1m' d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" bar=$'\e['"${FZX_COLORS[fzx_icon]:-38;5;180}m" r=$'\e[0m'
  [[ -n "${NO_COLOR:+x}" ]] && b="" d="" bar="" r=""
  fzx::require stats
  [[ -s "$FZX_STATS_FILE" ]] || { printf 'no stats recorded yet\n'; return 0; }
  fzx::_awk_when when
  awk -F'\t' -v m="$m" -v b="$b" -v d="$d" -v bar="$bar" -v r="$r" -v w="${FZF_PREVIEW_COLUMNS:-80}" "$when"'
    function top(arr, label,   k, n, i, j, t, key, cnt, shown, total) {
      n = 0; total = 0
      for (k in arr) { key[++n] = k; total += arr[k] }
      if (!n) return
      for (i = 2; i <= n; i++) for (j = i; j > 1 && (arr[key[j]] > arr[key[j - 1]] || (arr[key[j]] == arr[key[j - 1]] && key[j] < key[j - 1])); j--) { t = key[j]; key[j] = key[j - 1]; key[j - 1] = t }
      printf "\n%s%s%s\n", b, label, r
      for (i = 1; i <= n && i <= 8; i++) printf "  %-24s %5d  %s%3d%%%s\n", key[i], arr[key[i]], d, 100 * arr[key[i]] / total, r
      if (n > 8) printf "  %s... %d more%s\n", d, n - 8, r
    }
    $6 == "start" { startmod[$2] = $4 }
    $4 != m && !($6 == "exit" && startmod[$2] == m) && !($6 == "nav" && index($9 ":", "goto:" m ":") == 1) { next }
    $6 == "start" && $4 == m { runs++; opened[$5]++; hour[int(substr(when(int($1 / 1000)), 12, 2))]++; day[substr(when(int($1 / 1000)), 1, 10)]++; mine[$2] = 1 }
    $6 == "placement" && mine[$2] { place[$9]++ }
    $6 == "exit" && startmod[$2] == m { split($9, e, " "); k = e[2] == "hangup" || e[2] == "term" ? "abort" : e[2]; ends[k]++; nexit++ }
    $6 == "mode" && $4 == m { split($9, t, ">"); sub(/:.*/, "", t[2]); opened[t[2]]++ }
    $6 == "toggle" && $4 == m && $9 ~ /:on$/ { k = $9; sub(/:on$/, "", k); tog[k]++ }
    $6 == "sort" && $4 == m { n = split($9, t, ">"); srt[t[n]]++ }
    $6 == "action" && $4 == m { k = $9; rc = k; sub(/:[^:]*$/, "", k); sub(/.*:/, "", rc); act[k]++; if (rc != 0) actfail[k]++ }
    $6 == "nav" && index($9 ":", "goto:" m ":") == 1 && $4 != m { from[$4]++ }
    $6 == "nav" && $4 == m && $9 ~ /^goto:/ { k = substr($9, 6); sub(/:.*/, "", k); to[k]++ }
    $6 == "nav" && $4 == m && $9 == "back" { back++ }
    END {
      if (!runs && !length(from) && !length(act) && !length(opened)) { printf "no use of %s recorded yet\n", m; exit }
      nf = 0; for (k in from) nf += from[k]
      printf "%s%s%s  %d runs started here, on %d days", b, m, r, runs, length(day)
      if (nf) printf "; opened %d times from other screens", nf
      printf "\n"
      if (nexit) {
        printf "\n%sruns ended%s\n", b, r
        for (k in ends) printf "  %-24s %5d  %s%3d%%%s\n", k, ends[k], d, 100 * ends[k] / nexit, r
      }
      top(opened, "modes shown (started in, or switched to)")
      top(tog, "toggles turned on")
      top(srt, "sorts chosen")
      top(act, "actions")
      for (k in actfail) printf "  %s%s failed %d times%s\n", d, k, actfail[k], r
      top(from, "reached from")
      top(to, "went on to")
      if (back) printf "  %s(back %d times)%s\n", d, back, r
      top(place, "placements")
      if (runs) {
        printf "\n%shours of the day (runs started)%s\n", b, r
        max = 0; for (h = 0; h < 24; h++) if (hour[h] > max) max = hour[h]
        width = w - 12; if (width > 40) width = 40; if (width < 8) width = 8
        for (h = 0; h < 24; h++) if (hour[h]) {
          n = int(hour[h] * width / max + 0.5); if (n < 1) n = 1
          s = ""; for (i = 0; i < n; i++) s = s "█"
          printf "  %02d  %s%s%s %d\n", h, bar, s, r, hour[h]
        }
      }
    }' "$FZX_STATS_FILE"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" fzx
  fzx::preview "$@"
}
