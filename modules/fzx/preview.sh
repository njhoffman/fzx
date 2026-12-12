#!/usr/bin/env bash
# fzx preview. history: the entry's screen (module, mode, arguments, directory), when it was left, how it was shown
# (placement, layout, preview), its toggles, sort, scope and query, the item under the cursor and the selection

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# fzx::preview <entry | module (times)>
fzx::preview() {
  [[ "${FZX_MODE:-history}" == times ]] && { fzx::_fm_preview_times "${1:-}"; return; }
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
  v=""; fzx::_kv_get "$dir/cwd" v || :; row directory "${v/#$HOME/\~}"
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

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" fzx
  fzx::preview "$@"
}
